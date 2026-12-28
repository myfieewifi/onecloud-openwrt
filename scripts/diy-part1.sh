#!/bin/bash
# 在 openwrt 源码执行 feeds update 之前运行
set -e
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

# 只保留 packages / luci / nikki 三个 feed，全部走 GitHub 镜像
cp "${ROOT}/config/feeds.conf" feeds.conf
cat feeds.conf
