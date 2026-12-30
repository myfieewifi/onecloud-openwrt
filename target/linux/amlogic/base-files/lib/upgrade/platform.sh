# SPDX-License-Identifier: GPL-2.0-or-later
#
# sysupgrade for Amlogic Meson8b eMMC devices (Thunder OneCloud).
#
# The image is a full MBR disk image, but only the two partitions it declares
# are written: p1 (FAT boot: uImage/dtb/boot.scr) and p2 (ext4 rootfs). The
# MBR itself, the 4 MiB Amlogic bootloader gap in front of it and anything
# past p2 are never touched, so u-boot survives and the box stays recoverable
# without the USB Burning Tool.
#
# Why the remount: p2 is the running root. Writing an ext4 image over a
# read-write mounted filesystem lets the kernel's dirty pages land on top of
# the freshly written blocks. Root is flipped read-only and its cache dropped
# first, so nothing can be written back until the reboot at the end of
# stage2. Daemons that still try to write to / just fail, which is fine.
#
# Note: this replace-the-partitions scheme is what the older Meson8b trees
# got wrong -- they inherited the default mtd-based do_upgrade, and this SoC
# has no MTD at all (empty /proc/mtd), so sysupgrade never worked on those
# firmware builds.

REQUIRE_IMAGE_METADATA=1

platform_check_image() {
	local diskdev magic

	[ "$#" -gt 1 ] && return 1

	export_bootdevice && export_partdevice diskdev 0 || {
		v "Unable to determine boot device"
		return 1
	}

	get_image_dd "$1" of=/tmp/image.bs count=1 bs=512b
	magic=$(hexdump -v -n 2 -s 510 -e '1/1 "%02x"' /tmp/image.bs)
	rm -f /tmp/image.bs

	[ "$magic" = "55aa" ] || {
		v "Invalid image: no MBR signature found"
		return 1
	}

	return 0
}

platform_do_upgrade() {
	local diskdev partdev part start size devsize ro

	export_bootdevice && export_partdevice diskdev 0 || {
		v "Unable to determine boot device"
		return 1
	}

	v "Reading partition table from the image"
	get_image_dd "$1" of=/tmp/image.bs count=1 bs=512b
	get_partitions /tmp/image.bs image
	rm -f /tmp/image.bs

	[ -s /tmp/partmap.image ] || {
		v "Image has no usable partition table"
		return 1
	}

	# Sanity check the geometry before touching anything.
	while read part start size; do
		case "$part" in
		1|2) ;;
		*) continue ;;
		esac
		export_partdevice partdev "$part" || {
			v "Unable to find partition $part on /dev/$diskdev"
			return 1
		}
		devsize=$(cat "/sys/class/block/$partdev/size" 2>/dev/null)
		[ -n "$devsize" ] && [ "$size" -gt "$devsize" ] && {
			v "Refusing upgrade: image partition $part needs $size sectors, /dev/$partdev only has $devsize"
			return 1
		}
	done < /tmp/partmap.image

	# Freeze the running root filesystem before its blocks get overwritten.
	ro=0
	mount -o remount,ro / 2>/dev/null && ro=1
	sync
	echo 3 > /proc/sys/vm/drop_caches 2>/dev/null
	v "Root filesystem remounted read-only: $ro"

	while read part start size; do
		case "$part" in
		1|2) ;;
		*)
			v "Leaving partition $part on /dev/$diskdev alone"
			continue
			;;
		esac

		export_partdevice partdev "$part" || {
			v "Unable to find partition $part on /dev/$diskdev, skipped"
			continue
		}

		v "Writing image partition $part to /dev/$partdev..."
		get_image_dd "$1" of="/dev/$partdev" ibs=512 obs=1M \
			skip="$start" count="$size" conv=fsync || {
			[ "$ro" = 1 ] && mount -o remount,rw / 2>/dev/null
			return 1
		}
	done < /tmp/partmap.image

	sync
	rm -f /tmp/partmap.image
	sleep 1
}

platform_copy_config() {
	local partdev mnt=/tmp/sysupgrade-boot

	export_bootdevice && export_partdevice partdev 1 || return 0

	# 注意：platform_do_upgrade 成功时根分区仍然是只读的（有意如此，防止脏页
	# 覆盖刚写完的块）。旧的写法在只读根上 mkdir -p /boot 必然失败，然后
	# return 0 静默放弃，配置备份就丢了 —— 升级后重启发现配置全没，正是这个
	# 原因。这里改挂到 /tmp 下的目录：/tmp 是 tmpfs，只读根上也能 mkdir。
	mkdir -p "$mnt" 2>/dev/null
	if ! mount -t vfat -o rw,noatime "/dev/$partdev" "$mnt" 2>/dev/null; then
		# 兜底：/tmp 不可用时临时放开根，用 /boot
		mount -o remount,rw / 2>/dev/null
		mkdir -p /boot && mount -t vfat -o rw,noatime "/dev/$partdev" /boot || {
			v "无法挂载启动分区，配置备份未保存"
			return 0
		}
		mnt=/boot
	fi

	cp -af "$UPGRADE_BACKUP" "$mnt/$BACKUP_FILE" || v "复制配置备份失败"
	sync
	umount "$mnt" 2>/dev/null
}
