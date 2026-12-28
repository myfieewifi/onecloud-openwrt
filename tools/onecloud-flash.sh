#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
#
# onecloud-flash.sh -- 在玩客云（Amlogic S805 / meson8b）本机上把一份固件写进
# eMMC，然后重启。不需要拆机、不需要 USB Burning Tool。
#
# 为什么要有它：现网固件（kwrt / shiyu1314 那套）的 /lib/upgrade/platform.sh 走
# OpenWrt 默认的 mtd 升级路径，而 S805 根本没有 MTD（/proc/mtd 是空的），所以
# LuCI 里点「刷写固件」永远失败。本脚本不碰 /lib/upgrade，只用 tar/gzip/dd。
#
# 刷什么：Release 里的 *-flashkit.tar.gz，里面六件：
#   uImage         内核        -> 写进 p1 FAT
#   dtb            设备树      -> 写进 p1 FAT
#   boot.scr       u-boot 脚本 -> 写进 p1 FAT
#   rootfs.ext4.gz rootfs      -> 解压后 dd 到 p2
#   rootfs.size    rootfs 解压后的字节数（写盘前核对，gzip 的 ISIZE 会 4G 溢出）
#   rootfs.sha256  解压后镜像的 sha256（写盘后回读同样字节数比对，逐块确认落盘）
#
# 用法（在玩客云上以 root 执行）：
#   sh onecloud-flash.sh --kit <url 或本地路径> [选项]
#
#   --kit PATH|URL     flashkit.tar.gz
#   --keep-config      当前 /etc/config 备份到 p1，新固件首启自动还原
#   --backup-dir DIR   刷机前把 /opt/docker 打包到 DIR（青龙/容器数据都在这）
#   --snapshot-dir DIR 额外把当前整个 rootfs 打包成 tar.gz 存到 DIR（慢，但能整体回滚）
#   --work-dir DIR     下载/解包目录，默认 /tmp，tmpfs 不够自动退到 /mnt/sda1
#   --no-verify        跳过写后回读 sha256 校验（不建议）
#   --force-reboot     校验失败也照样重启（不建议）
#   --check            只体检：板型/工具/空间/kit 内容/尺寸/校验和，不写任何东西
#   --no-reboot        写完不自动重启
#   --yes              跳过交互确认
#
# 只写 p1(FAT boot) 和 p2(ext4 rootfs)：MBR、p1 前 4MiB 的 Amlogic bootloader
# 区、p2 之后的空间一律不动，u-boot 不会被写坏。

set -u

KIT=""
KEEP_CONFIG=0
BACKUP_DIR=""
SNAP_DIR=""
WORK_DIR=""
CHECK_ONLY=0
DO_REBOOT=1
DO_VERIFY=1
FORCE_REBOOT=0
ASSUME_YES=0

log()  { printf '[flash] %s\n' "$*"; }
warn() { printf '[flash] !! %s\n' "$*"; }
die()  { printf '[flash] 错误: %s\n' "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
	case "$1" in
	--kit)          KIT="$2"; shift 2 ;;
	--kit=*)        KIT="${1#*=}"; shift ;;
	--keep-config)  KEEP_CONFIG=1; shift ;;
	--backup-dir)   BACKUP_DIR="$2"; shift 2 ;;
	--backup-dir=*) BACKUP_DIR="${1#*=}"; shift ;;
	--snapshot-dir)   SNAP_DIR="$2"; shift 2 ;;
	--snapshot-dir=*) SNAP_DIR="${1#*=}"; shift ;;
	--work-dir)     WORK_DIR="$2"; shift 2 ;;
	--work-dir=*)   WORK_DIR="${1#*=}"; shift ;;
	--no-verify)    DO_VERIFY=0; shift ;;
	--force-reboot) FORCE_REBOOT=1; shift ;;
	--check)        CHECK_ONLY=1; shift ;;
	--no-reboot)    DO_REBOOT=0; shift ;;
	--yes|-y)       ASSUME_YES=1; shift ;;
	-h|--help)      sed -n '2,42p' "$0"; exit 0 ;;
	*) die "未知参数: $1（--help 看用法）" ;;
	esac
done

# ---------- 1. 认板子 / 认工具 ----------
[ "$(id -u)" = 0 ] || die "请用 root 执行"

BOARD=$(cat /tmp/sysinfo/board_name 2>/dev/null)
[ "$BOARD" = "thunder,onecloud" ] || die "这台不是玩客云一代（board_name=$BOARD），拒绝执行"
[ -b /dev/mmcblk1p1 ] && [ -b /dev/mmcblk1p2 ] || die "找不到 /dev/mmcblk1p1 或 p2"

log "板型: $BOARD ($(cat /tmp/sysinfo/model 2>/dev/null))"
log "系统: $(. /etc/openwrt_release 2>/dev/null; echo "$DISTRIB_DESCRIPTION")   内核 $(uname -r)"

MISSING=""
for t in dd gzip awk tar mount umount sync; do
	command -v "$t" >/dev/null 2>&1 || MISSING="$MISSING $t"
done
[ -z "$MISSING" ] || die "缺少命令:$MISSING"
DL=""
for t in wget curl; do command -v "$t" >/dev/null 2>&1 && { DL=$t; break; }; done
log "工具齐全；下载器: ${DL:-无（只能刷本机已有的 kit 文件）}"

P1_SZ=$(cat /sys/class/block/mmcblk1p1/size 2>/dev/null)
P2_SZ=$(cat /sys/class/block/mmcblk1p2/size 2>/dev/null)
[ -n "$P1_SZ" ] && [ -n "$P2_SZ" ] || die "读不到分区容量"
log "p1(FAT): $((P1_SZ / 2048)) MiB    p2(rootfs): $((P2_SZ / 2048)) MiB"
log "空间: / 剩 $(df -k / | awk 'NR==2{print int($4/1024)}') MiB, /tmp 剩 $(df -k /tmp | awk 'NR==2{print int($4/1024)}') MiB"

if [ -z "$KIT" ]; then
	if [ "$CHECK_ONLY" = 1 ]; then
		log "--check 通过（没给 --kit，只体检了板型和工具）。"
		exit 0
	fi
	die "缺少 --kit（flashkit.tar.gz 的 URL 或路径）"
fi

# ---------- 2. 工作目录 ----------
if [ -z "$WORK_DIR" ]; then
	WORK_DIR=/tmp
	case "$KIT" in
	http://*|https://*)
		# 远端 kit 先估空间：/tmp 是 tmpfs（半个内存），别拿它装几百兆
		free_tmp=$(df -k /tmp | awk 'NR==2{print $4}')
		if [ "$free_tmp" -lt 400000 ] && [ -w /mnt/sda1 ]; then
			WORK_DIR=/mnt/sda1/.onecloud-flash
			log "/tmp 只有 $((free_tmp / 1024)) MiB，改用 $WORK_DIR"
		fi
		;;
	esac
fi
mkdir -p "$WORK_DIR" || die "建不了工作目录 $WORK_DIR"
log "工作目录: $WORK_DIR"

# ---------- 3. 拿 kit ----------
case "$KIT" in
http://*|https://*)
	[ -n "$DL" ] || die "没有 wget/curl，无法下载；请先在电脑上下载 kit，再用 --kit 指本地路径"
	KITFILE="$WORK_DIR/flashkit.tar.gz"
	log "下载: $KIT"
	if [ "$DL" = wget ]; then
		wget -O "$KITFILE" "$KIT" || die "下载失败"
	else
		curl -fL -o "$KITFILE" "$KIT" || die "下载失败"
	fi
	KIT="$KITFILE"
	;;
*)	[ -f "$KIT" ] || die "kit 不存在: $KIT" ;;
esac
log "kit: $KIT ($(du -k "$KIT" | awk '{print int($1/1024)}') MiB)"

# ---------- 4. 解包 + 校验内容 ----------
EX="$WORK_DIR/kit"
rm -rf "$EX"
mkdir -p "$EX"
tar xzf "$KIT" -C "$EX" || die "kit 解包失败（不是 flashkit.tar.gz？）"

for f in uImage dtb boot.scr rootfs.ext4.gz rootfs.size; do
	[ -s "$EX/$f" ] || die "kit 里缺 $f"
done
uimg=$(wc -c < "$EX/uImage")
dtb=$(wc -c < "$EX/dtb")
bscr=$(wc -c < "$EX/boot.scr")
[ "$uimg" -gt 1000000 ] || die "uImage 只有 $uimg 字节，不像是内核"
[ "$dtb" -gt 1000 ] || die "dtb 只有 $dtb 字节"
[ "$bscr" -gt 100 ] || die "boot.scr 只有 $bscr 字节"

rs_raw=$(awk '{gsub(/[^0-9]/, "", $0); print $0}' "$EX/rootfs.size")
[ -n "$rs_raw" ] && [ "$rs_raw" -gt 1000000 ] || die "rootfs.size 内容不对"
p2_bytes=$((P2_SZ * 512))
[ "$rs_raw" -le "$p2_bytes" ] || die "rootfs $((rs_raw / 1024 / 1024)) MiB > p2 $((p2_bytes / 1024 / 1024)) MiB，放不下"

log "uImage: $((uimg / 1024)) KiB"
log "dtb: $dtb 字节"
log "boot.scr: $bscr 字节"
log "rootfs: $((rs_raw / 1024 / 1024)) MiB（解压后）<= p2 $((p2_bytes / 1024 / 1024)) MiB ✓"

# gzip -t：把整个 gz 流解一遍并核对 CRC32，坏包在写盘前就拦下
log "校验 rootfs.ext4.gz（gzip -t，约 1~3 分钟）..."
gzip -t "$EX/rootfs.ext4.gz" || die "rootfs.ext4.gz 校验失败（包坏了，重新下载 kit）"
log "gzip CRC 正常"

# 写后回读比对用的 sha256（新 kit 有，旧 kit 没有）
RS_SHA=""
if [ -s "$EX/rootfs.sha256" ]; then
	RS_SHA=$(tr -d ' \r\n' < "$EX/rootfs.sha256")
	case "$RS_SHA" in
	*[!0-9a-fA-F]*) warn "rootfs.sha256 内容不合法，忽略"; RS_SHA="" ;;
	esac
	[ ${#RS_SHA} -eq 64 ] || { warn "rootfs.sha256 长度不对，忽略"; RS_SHA=""; }
fi
if [ -z "$RS_SHA" ]; then
	warn "kit 里没有 rootfs.sha256（旧包），写盘后只能做 gzip CRC 校验"
	DO_VERIFY=0
else
	log "rootfs.sha256: $RS_SHA"
fi

# boot 三件套 + 可能的配置备份要放进 268MB 的 p1
boot_need=$(( (uimg + dtb + bscr) / 1024 / 1024 + 1 ))
log "p1 需要约 ${boot_need} MiB（p1 共 $((P1_SZ / 2048)) MiB）"

if [ "$CHECK_ONLY" = 1 ]; then
	log "--check 通过：板型/工具/kit/gzip CRC/尺寸都对，**没有写任何东西**。"
	log "去掉 --check 并加 --yes 才会真正刷入。"
	exit 0
fi

# ---------- 5. 确认 ----------
cat <<EOF

即将刷入：
  kit      $KIT
  boot     /dev/mmcblk1p1  <- uImage / dtb / boot.scr
  rootfs   /dev/mmcblk1p2  <- rootfs.ext4.gz 写入 $((rs_raw / 1024 / 1024)) MiB
  保留配置 $([ "$KEEP_CONFIG" = 1 ] && echo '是' || echo '否')
  备份     ${BACKUP_DIR:-不备份}
  整盘快照 ${SNAP_DIR:-不做}
  写后校验 $([ "$DO_VERIFY" = 1 ] && echo "是（回读 sha256 比对）" || echo '否')
  重启     $([ "$DO_REBOOT" = 1 ] && echo '是' || echo '否')
EOF
if [ "$ASSUME_YES" != 1 ]; then
	printf '确认继续？输入 yes 回车: '
	read -r a
	[ "$a" = "yes" ] || { log "已取消"; exit 0; }
fi

# ---------- 6. 备份 ----------
TS=$(date +%Y%m%d-%H%M%S 2>/dev/null)
[ -n "$TS" ] || TS=manual

if [ -n "$BACKUP_DIR" ]; then
	mkdir -p "$BACKUP_DIR" || die "建不了备份目录 $BACKUP_DIR"

	# 先算要多少地方：容器数据 + 一份 rootfs 快照
	need_mb=0
	[ -d /opt/docker ] && need_mb=$(( $(du -sk /opt/docker | awk '{print $1}') / 1024 ))
	have_mb=$(df -k "$BACKUP_DIR" | awk 'NR==2{print int($4/1024)}')
	log "备份空间: 需要约 ${need_mb} MiB，$BACKUP_DIR 可用 ${have_mb} MiB"
	[ "$have_mb" -gt $((need_mb + 512)) ] || die "备份空间不够，别刷（先清一下 $BACKUP_DIR）"

	if [ -d /opt/docker ]; then
		log "备份 /opt/docker -> $BACKUP_DIR/opt-docker-$TS.tar.gz（容器数据，可能几 GB）"
		tar czf "$BACKUP_DIR/opt-docker-$TS.tar.gz" -C /opt docker || die "备份 /opt/docker 失败"
	fi
	tar czf "$BACKUP_DIR/etc-config-$TS.tar.gz" -C / etc/config 2>/dev/null
	log "备份完成: $BACKUP_DIR"
fi

# 整盘快照：当前 rootfs 全打包（排除伪文件系统和已单独备份的容器数据），
# 万新固件起来后不对劲，可以从快照里把文件捞回来。
if [ -n "$SNAP_DIR" ]; then
	mkdir -p "$SNAP_DIR" || die "建不了快照目录 $SNAP_DIR"
	need_mb=$(df -k / | awk 'NR==2{print int($3/1024)}')
	have_mb=$(df -k "$SNAP_DIR" | awk 'NR==2{print int($4/1024)}')
	log "快照空间: 当前 / 已用 ${need_mb} MiB（压缩后更小），$SNAP_DIR 可用 ${have_mb} MiB"
	[ "$have_mb" -gt $((need_mb / 2 + 512)) ] || die "快照空间不够"
	cat > "$WORK_DIR/snap-exclude.txt" <<EOF
/proc
/sys
/dev
/tmp
/mnt
/run
/var/run
/opt/docker
EOF
	log "打快照 -> $SNAP_DIR/rootfs-$TS.tar.gz（较慢，5~15 分钟）"
	tar czf "$SNAP_DIR/rootfs-$TS.tar.gz" -X "$WORK_DIR/snap-exclude.txt" -C / . || die "打快照失败"
	log "快照完成: $SNAP_DIR/rootfs-$TS.tar.gz"
fi

if [ "$KEEP_CONFIG" = 1 ]; then
	tar czf "$WORK_DIR/sysupgrade.tgz" -C / etc/config 2>/dev/null || die "打包 /etc/config 失败"
	# 文件名必须是 sysupgrade.tgz：/lib/upgrade/common.sh 里 export BACKUP_FILE=sysupgrade.tgz，
	# 新固件的 lib/preinit/79_move_config 就按这个名字从 p1 取回来。
	BACKUP_FILE=sysupgrade.tgz
	log "配置包: $WORK_DIR/sysupgrade.tgz -> p1/$BACKUP_FILE（首启 79_move_config 还原）"
fi

# ---------- 7. 写 boot 分区 ----------
umount /mnt/mmcblk1p1 2>/dev/null
umount /mnt/boot 2>/dev/null
mkdir -p /mnt/boot-flash
mount -t vfat -o rw,noatime /dev/mmcblk1p1 /mnt/boot-flash || die "挂不上 p1（FAT）"

if [ -n "$BACKUP_DIR" ]; then
	mkdir -p "$BACKUP_DIR/boot-$TS"
	cp -f /mnt/boot-flash/uImage /mnt/boot-flash/dtb /mnt/boot-flash/boot.scr \
		"$BACKUP_DIR/boot-$TS/" 2>/dev/null
	log "旧的 boot 三件套已备份到 $BACKUP_DIR/boot-$TS"
fi

log "写 p1: uImage / dtb / boot.scr"
cp -f "$EX/uImage"   /mnt/boot-flash/uImage   || die "写 uImage 失败"
cp -f "$EX/dtb"      /mnt/boot-flash/dtb      || die "写 dtb 失败"
cp -f "$EX/boot.scr" /mnt/boot-flash/boot.scr || die "写 boot.scr 失败"
if [ "$KEEP_CONFIG" = 1 ]; then
	cp -f "$WORK_DIR/sysupgrade.tgz" "/mnt/boot-flash/$BACKUP_FILE" && \
		log "配置已放到 p1/$BACKUP_FILE（首启由 79_move_config 还原）"
fi
sync
ls -l /mnt/boot-flash
umount /mnt/boot-flash

# ---------- 8. 冻结 / ，再写 rootfs ----------
log "把 / 重新挂成只读（防止旧系统的脏页盖掉新写入的数据）"
mount -o remount,ro / 2>/dev/null || warn "remount ro 失败，继续（风险略高）"
sync
echo 3 > /proc/sys/vm/drop_caches 2>/dev/null

log "写 p2: rootfs 解压直写 $((rs_raw / 1024 / 1024)) MiB，预计 3~6 分钟"
gzip -dc "$EX/rootfs.ext4.gz" | dd of=/dev/mmcblk1p2 bs=1M conv=fsync
rc=$?
sync
[ "$rc" = 0 ] || { warn "dd 退出码 $rc，请检查 eMMC 错误"; exit 1; }

# ---------- 9. 写后校验：回读 p2 同样字节数，比对构建时算好的 sha256 ----------
VERIFY_OK=1
if [ "$DO_VERIFY" = 1 ]; then
	log "回读校验：读 $((rs_raw / 1024 / 1024)) MiB 算 sha256，预计 2~5 分钟"
	got=$(head -c "$rs_raw" /dev/mmcblk1p2 | sha256sum | awk '{print $1}')
	if [ "$got" = "$RS_SHA" ]; then
		log "sha256 一致 ✓（$got）——每一块都确实落盘了"
	else
		VERIFY_OK=0
		warn "sha256 不一致：期望 $RS_SHA 实得 $got"
	fi
fi

if [ "$VERIFY_OK" = 1 ]; then
	log "写入完成。新固件默认 LAN 192.168.123.23/24，网关 192.168.123.1，root/password"
else
	warn "写入校验失败，**不建议重启**。可重跑一次；确要重启请加 --force-reboot"
	[ "$FORCE_REBOOT" = 1 ] || { warn "已停在写盘后、重启前。修好后手动 reboot -f"; exit 2; }
fi

if [ "$DO_REBOOT" = 1 ]; then
	log "重启..."
	reboot -f
	sleep 60
else
	warn "--no-reboot：不要再操作这台机器，手动 reboot -f 生效"
fi
