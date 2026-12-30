#!/bin/bash
# 在 feeds install 之后、make 之前运行：把本仓库对上游 LuCI 应用的修正覆盖回 feed 源码。
#
# 修的是什么：
#   1) view/cloudflared/tunnels.js
#      上游直接 exec `cloudflared tunnel list` 并把异常抛给 LuCI。Token 模式（只有 token、
#      没有 cert.pem）下这条命令必然失败，整页就卡在「加载视图中…」。
#   2) view/cloudflared/log.js
#      上游把日志塞进 textarea.innerHTML，textarea 只认 .value，所以日志永远空白。
#
# 覆盖的是 feed 里的源文件，构建时仍会按 luci.mk 正常做 JS 压缩并打进
# luci-app-cloudflared 包，不需要额外新增包。
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CF="$ROOT/openwrt/feeds/luci/applications/luci-app-cloudflared"

[ -d "$CF/htdocs/luci-static/resources/view/cloudflared" ] || {
	echo "::error::找不到 cloudflared 视图目录：$CF/htdocs/luci-static/resources/view/cloudflared"
	exit 1
}

for f in tunnels.js log.js; do
	src="$ROOT/overlay/luci-app-cloudflared/$f"
	dst="$CF/htdocs/luci-static/resources/view/cloudflared/$f"

	[ -f "$src" ] || { echo "::error::缺少覆盖文件 $src"; exit 1; }
	cp -f "$src" "$dst"
	grep -q 'onecloud-fix' "$dst" || { echo "::error::覆盖 $f 后校验失败（没看到标记）"; exit 1; }
	echo "已覆盖 cloudflared/$f（$(wc -c < "$dst") 字节）"
done

# 让这两个包在本轮 make 里一定会重新打包，不吃旧的构建残留
touch "$CF/Makefile"

echo "patch-feeds: 完成"
