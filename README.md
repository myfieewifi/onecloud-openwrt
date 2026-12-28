# 玩客云 → OpenWrt 25.12（Nikki + Docker + Cloudflared）GitHub Actions 编译工程

给一代玩客云（Thunder OneCloud，Amlogic S805 / meson8b）自动编译一份**精简**固件：
系统本体 + LuCI + 只保留三件常用软件 —— **Nikki（mihomo 透明代理）**、**Docker**、
**cloudflared（Cloudflare Tunnel）**，其余外设和杂项全部裁掉。

固件在 GitHub Actions 的 4 核 runner 上编，一次约 40–60 分钟；本仓库已按**你现网那台机器**
（`192.168.123.23`）的实测结果调过默认值和刷机路径，不是通用模板。

---

## 一、先看实测（本工程就是按这张表定的默认值）

| 项 | 实测值 |
| --- | --- |
| 现网固件 | OpenWrt **25.12.7**，`DISTRIB_REVISION='by shiyu1314'`，2026.12.23 构建 |
| 内核 | **6.12.122**（armv7l，与本工程同一 25.12 分支口径） |
| 板型 | `/tmp/sysinfo/board_name` = `thunder,onecloud`，`model` = WS1608 |
| 分区 | p1 268 MB FAT16（`uImage` 14 MB + `dtb` + `boot.scr`）、p2 **7533 MB ext4**（`/`，已用 4.1 G） |
| 启动 | u-boot 从 eMMC p1 FAT 读 `boot.scr` → `uImage` + `dtb`，内核 cmdline `root=/dev/mmcblk1p2` |
| **升级能力** | **`/proc/mtd` 是空的，而 `/lib/upgrade/platform.sh` 走 `default_do_upgrade` → `mtd write`**：现网固件在 LuCI 里点「刷写固件」永远失败 |
| 包管理 | **apk**（25.12 起），372 个包；源是 `https://jkkk.cc.cd/arm_cortex-a5_neon-vfpv4/...`（官方源没有这个 target/架构） |
| 现有负载 | dockerd 数据目录 `/opt/docker`（**3.3 G**，跑着青龙 `whyour/qinglong` 和一个 php 容器）、Nikki 已启用 |
| 其它 | USB 盘 `/dev/sda1` 28.6 G 挂 `/mnt/sda1`（里面有 `backup/`），zram 249 MB |

由此定下的三件事：

1. **rootfs 直接按真实 p2 出**（`ROOTFS_PARTSIZE=7000`，镜像里几乎全是零块，gz 后很小），
   刷完就是 7.3 G 可用，不依赖首启 `resize2fs` 扩容 —— 不会出现「刷完只剩 512 M、装不下镜像」。
2. **默认网络与现网对齐**：LAN `192.168.123.23/24`，网关/DNS `192.168.123.1`。刷完不用改任何东西就能连上。
3. **两条刷机通道**，因为现网固件自己刷不进去（见上表）：
   - 第一次：`flash_onecloud.py --kit *-flashkit.tar.gz`，写 p1 三件套 + 把 rootfs 解压直写 p2，**不拆机**；
   - 以后：LuCI 里正常升级（本工程的 `platform.sh` 是块设备写法，不是 mtd）。

---

## 二、怎么用

1. 把本仓库推到你自己的 GitHub 仓库（main 分支）。
2. **Settings → Actions → General**，Workflow permissions 选可读写（发 Release 需要）。
3. **Actions → build-onecloud → Run workflow**，两项可改：
   - `lan_ip`：默认 `192.168.123.23`
   - `rootfs_mb`：默认 `7000`（按实测 eMMC；想省体积可改小，但小于 p2 就需要首启扩容）
4. 产物（Artifacts / Releases）：

| 文件 | 用途 |
| --- | --- |
| `*-flashkit.tar.gz` | **首次刷机用**：`uImage`+`dtb`+`boot.scr`+`rootfs.ext4.gz`+`rootfs.size`+`rootfs.sha256` |
| `*-sysupgrade.img.gz` | 整盘镜像，**以后升级**用（LuCI，只写 p1+p2，不动 u-boot） |
| `*-emmc.burn.img.xz` | 救砖用，Amlogic USB Burning Tool |
| `*-uImage` `*-dtb` `*-boot.scr` | 启动三件套单文件，手工救砖/替换用 |
| `flash_onecloud.py` `onecloud-flash.sh` | 刷机工具（随 Release 一起发） |
| `*.manifest` / `build.config` | 本次固件的包清单 / 实际 `.config` |

改 `config/`、`files/`、`target/`、`scripts/` 后 push 会自动跑；每月 1 日跟一次 25.12 分支。

---

## 三、刷机（对着现网这台，192.168.123.23 / password）

### 第 1 步：先只检查，不写盘

```powershell
python -m pip install paramiko
python flash_onecloud.py --check
```

它会连上去、确认板型是 `thunder,onecloud`、检查 `dd/gzip/awk/tar/mount` 是否齐全、
打印 p1/p2 容量和剩余空间，然后退出。**这一步一个字节都不会写。**

拿到 kit 之后再验一次尺寸（kit 里的 rootfs 是否放得下 p2）：

```powershell
python flash_onecloud.py --kit .\openwrt-...-flashkit.tar.gz --check
```

> 为什么第一次不能用 `*-sysupgrade.img.gz`：你现网这台的 busybox 被裁过，
> **没有 `od`/`hexdump`**，整盘镜像没法在设备上解析 MBR 再分段写；kit 方案只依赖
> `tar`/`gzip`/`dd`，全部实测存在。

### 第 2 步：备份 + 校验 + 写盘（一个命令全干完）

```powershell
python flash_onecloud.py `
  --kit .\openwrt-25.12-...-flashkit.tar.gz `
  --keep-config `
  --backup-dir /mnt/sda1 `
  --snapshot-dir /mnt/sda1/snapshots `
  --yes
```

它按这个顺序做，任何一步不通过就停：

1. **校验 kit**：`gzip -t` 把整个 `rootfs.ext4.gz` 解一遍核 CRC32，坏包在写盘前就被拦下；
2. **备份**：`/opt/docker`（青龙数据 3.3 G）、`/etc/config`、旧 boot 三件套打包到 `/mnt/sda1`；
   `--snapshot-dir` 再额外把当前整个 rootfs 打成 `rootfs-<时间>.tar.gz`（可整体回滚文件）；
3. **写 p1**：`uImage`/`dtb`/`boot.scr`，`--keep-config` 时把配置包 `sysupgrade.tgz` 一起放进去；
4. **冻结 / 再写 p2**：`mount -o remount,ro /` + `sync` + 丢缓存，然后 `gzip -dc | dd of=/dev/mmcblk1p2 bs=1M conv=fsync`；
5. **写后回读校验**：从 p2 回读同样字节数算 sha256，和 kit 里构建时算好的 `rootfs.sha256` 比对，
   **一致才重启**；不一致就停在重启前（退出码 2），不会把一个半截 rootfs 拿去启动；
6. `reboot -f`，60–90 秒后 `http://192.168.123.23/`，`root` / `password`。

不碰 MBR、p1 前 4 MiB 的 Amlogic bootloader 区、p2 之后的空间 —— u-boot 不会被写坏。

### 第 3 步：恢复容器

```sh
cd /mnt/sda1 && tar xzf opt-docker-<时间>.tar.gz -C /opt
/etc/init.d/dockerd restart && docker ps -a
```

### 以后升级

LuCI → 系统 → 备份/刷写固件，直接传 `*-sysupgrade.img.gz`。`platform.sh` 会读镜像 MBR，
只写 p1/p2，写前先 `mount -o remount,ro /`，写完 stage2 重启。

### 救砖（刷坏了才用）

`*-emmc.burn.img.xz` 解压 → Amlogic USB Burning Tool → 勾「擦除 flash」「擦除 bootloader」→
按主板版本（1.0 / 1.3）短接 → 上电识别后松开 → 开始。

---

## 四、编了什么

| 项 | 值 |
| --- | --- |
| 核心 | OpenWrt `openwrt-25.12`（克隆时取最新；现网同分支，内核同为 6.12.122） |
| 目标 | `amlogic/meson8b` → `thunder-onecloud`（arm_cortex-a5 + neon-vfpv4） |
| 代理 | Nikki 2026.12.12 + mihomo-meta 1.19.35（`with_gvisor`）+ LuCI 中文 |
| 隧道 | cloudflared 2026.12.2 + luci-app-cloudflared（token 在 LuCI「服务 → Cloudflared」填，或 `uci set cloudflared.@cloudflared[0].token=xxx`） |
| 容器 | docker / dockerd / containerd / runc + luci-app-dockerman（**不带 compose**，要就 `apk add docker-compose`） |
| 内核模块 | tun、nft-tproxy、nft-socket、inet-diag、dummy、veth、br-netfilter、zram-lz4；overlayfs 内建 |
| 分区 | boot 32 MiB FAT + rootfs **7000 MiB** ext4（对齐真实 p2，免扩容） |
| 默认 | LAN `192.168.123.23/24`（网关 `.1`），`root`/`password`，Asia/Shanghai，zram 512 MiB lz4 |
| 软件源 | 预置 `jkkk.cc.cd` 的 25.12 arm_cortex-a5_neon-vfpv4 源（`files/etc/apk/repositories.d/distfeeds.list`） |

首启脚本 `files/etc/uci-defaults/99-onecloud`：时区/NTP、zram、LAN 网关与 DNS、预建 `wan`（USB 网卡 eth1）、
启用 dockerd（`/opt/docker`，`log_driver=local` 少写 eMMC），**Nikki 默认关闭**，填订阅后在 LuCI「服务 → Nikki」开。

---

## 五、目录

```
.github/workflows/build.yml   # 克隆 → 叠加 → feeds → .config → 校验 → 编译 → 拆包 → Release
config/
  onecloud.config             # 要的包（defconfig 补依赖；改这里加包）
  feeds.conf                  # packages / luci / nikki，走 GitHub 镜像
files/                        # 板级覆盖：banner、sysctl、uci-defaults、apk 源
target/linux/amlogic/         # meson8b 目标：DTS、config-6.12、FAT boot + ext4 打包、platform.sh、首启扩容
tools/
  onecloud-flash.sh           # 设备端刷机脚本（kit → p1 三件套 + rootfs 直写 p2）
  flash_onecloud.py           # 电脑端驱动（paramiko，上传脚本/kit 并跑）
scripts/
  diy-part1.sh                # feeds 前：写 feeds.conf
  diy-part2.sh                # defconfig 前：LAN IP、主机名、默认密码
```

`target/linux/amlogic` 是社区适配层（官方 25.12 没有 amlogic 目标），内核补丁原样保留未改。

---

## 六、几个实话

- **32 位 ARM 的 Docker 只能跑 `arm32v7` 镜像**，amd64/arm64 会 exec format error。
- **1 GB 内存**：青龙能跑，但同时再挂几个容器就吃紧；zram 512 MiB 已经在兜。
- **单网口**：整机只有 eth0；现在这台是「客户端/旁路由」摆法（网关指向 192.168.123.1）。要自己拨号得插 USB 网卡（预置 `eth1`）。
- **刷机会清掉 `/opt/docker`**（3.3 G 青龙数据），务必先备份到 `/mnt/sda1` 或电脑。
- `resize2fs` 首启扩容脚本（`77_resize_ext4_root`）仍在，但只在 `rootfs_mb` 小于真实 p2 时才动；
  默认 7000 与 p2 对齐，它自己会跳过。要缩小固件体积就把 `rootfs_mb` 调小。
- 内核 6.12 是 25.12 系列口径；6.18 需要另一套内核补丁，不属本仓库范围。
