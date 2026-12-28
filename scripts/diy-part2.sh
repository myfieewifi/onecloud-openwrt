#!/bin/bash
# 在 openwrt 源码执行 feeds install 之后、make defconfig 之前运行
#
# 默认值与这台玩客云的现网环境对齐（实测 192.168.123.23，网关 192.168.123.1），
# 刷完不改任何东西就能从电脑直接打开 LuCI / SSH，不会出现「刷完回到
# 10.10.10.1、找不到设备」。网关和 DNS 由 files/etc/uci-defaults/99-onecloud
# 补齐（用 uci 写，比改 config_generate 稳）。
set -euo pipefail

LAN_IP="${LAN_IP:-192.168.123.23}"
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CFG=package/base-files/files/bin/config_generate

# LAN 地址 + 主机名
sed -i "s/192\.168\.1\.1/${LAN_IP}/g" "$CFG"
sed -i "s/hostname='OpenWrt'/hostname='OneCloud'/g" "$CFG"

# 默认密码 password（首启请立刻改）
sed -i 's|^root:::0:99999:7:::|root:$1$V4UetPzk$CYXluq4wUazHjmCDBCqXF.::0:99999:7:::|' \
	package/base-files/files/etc/shadow

# 版本号里带上编译日期，方便认固件
if [ -f package/base-files/files/etc/openwrt_release ]; then
	sed -i "s|DISTRIB_REVISION='.*'|DISTRIB_REVISION='R$(date +%Y.%m.%d)'|g" \
		package/base-files/files/etc/openwrt_release
fi

echo "diy-part2: LAN=${LAN_IP}"
