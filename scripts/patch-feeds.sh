#!/bin/bash
# 在 feeds install 之后、make 之前运行：把本仓库对上游 LuCI 应用的修正覆盖回 feed 源码。
#
# 修的是什么：
#   1) view/cloudflared/tunnels.js
#      上游直接 exec `cloudflared tunnel list` 并把异常抛给 LuCI。Token 模式（只有 token、
#      没有 cert.pem）下这条命令必然失败，整页就卡在「加载视图中…」。
#   2) view/cloudflared/log.js
#      上游把日志塞进 textarea.innerHTML，textarea 只认 .value，所以日志永远空白。
#   3) cloudflared 的 init 脚本把 stderr 丢给 procd：每行 INFO 都被记成 daemon.err，
#      syslog 里全是假报错（实测 255 条）。日志本来已经写 --logfile，这里关掉 stderr。
#   4) Dockerman 挂在「服务 → Dockerman JS」下：把菜单整棵挪到一级分类 "Docker"，
#      二级项中文化，让它在侧边栏和「网络 / 服务」同级。
#
# 为什么视图文件带版本号（r20260101）：
#   LuCI 视图 URL 形如 /luci-static/resources/view/cloudflared/log.js?v=26.363.61380~1d5ca2b，
#   ?v 取自 luci-base 包版本，不随我们改文件而变。浏览器会一直用 force-cache 里的旧 JS，
#   结果就是"设备上文件明明改好了，页面上还是旧的"。换文件名 = 换 URL，缓存自然失效。
#   以后改这些页面，把 VER 换成新的日期再推即可。
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CF="$ROOT/openwrt/feeds/luci/applications/luci-app-cloudflared"
DK="$ROOT/openwrt/feeds/luci/applications/luci-app-dockerman"
VER="r20260101"

# ---------------------------------------------------------------- 1. CF 隧道页 / 日志页
CFV="$CF/htdocs/luci-static/resources/view/cloudflared"
[ -d "$CFV" ] || { echo "::error::找不到 cloudflared 视图目录：$CFV"; exit 1; }

rm -f "$CFV/tunnels.js" "$CFV/log.js"
for f in tunnels log; do
	src="$ROOT/overlay/luci-app-cloudflared/$f-$VER.js"
	dst="$CFV/$f-$VER.js"

	[ -f "$src" ] || { echo "::error::缺少覆盖文件 $src"; exit 1; }
	cp -f "$src" "$dst"
	grep -q 'onecloud-fix' "$dst" || { echo "::error::覆盖 $f 后校验失败（没看到标记）"; exit 1; }
	echo "已覆盖 cloudflared/$f-$VER.js（$(wc -c < "$dst") 字节）"
done

# 菜单里的 path 必须跟着文件名一起改，否则 LuCI 找不到视图
CFMENU="$(find "$CF" -path '*menu.d*' -name 'luci-app-cloudflared.json' | head -1)"
[ -n "$CFMENU" ] || { echo "::error::找不到 cloudflared 的 menu.d json"; exit 1; }
sed -i -E "s#(\"path\": \"cloudflared/(tunnels|log))\"#\1-$VER\"#" "$CFMENU"
grep -q "\"cloudflared/tunnels-$VER\"" "$CFMENU" || { echo "::error::CF 隧道页菜单 path 没改成 $VER"; exit 1; }
grep -q "\"cloudflared/log-$VER\"" "$CFMENU" || { echo "::error::CF 日志页菜单 path 没改成 $VER"; exit 1; }

# ---------------------------------------------------------------- 2. cloudflared 不再刷 syslog
# 注意：服务脚本在 packages feed 的 net/cloudflared，luci-app-cloudflared 只有界面，
# 别在 luci 应用目录里找 init 脚本（上一轮就栽在这里）。
CFINIT=""
for p in \
	"$ROOT/openwrt/feeds/packages/net/cloudflared/files/cloudflared.init" \
	"$ROOT/openwrt/feeds/packages/net/cloudflared/root/etc/init.d/cloudflared"; do
	if [ -f "$p" ]; then
		CFINIT="$p"
		break
	fi
done
[ -n "$CFINIT" ] || CFINIT="$(find "$ROOT/openwrt/feeds" -name 'cloudflared.init' 2>/dev/null | head -1)"

if [ -n "$CFINIT" ] && grep -q 'procd_set_param stderr 1' "$CFINIT"; then
	sed -i 's/procd_set_param stderr 1/procd_set_param stderr 0/' "$CFINIT"
	grep -q 'procd_set_param stderr 0' "$CFINIT" || { echo "::error::cloudflared 的 stderr 没关掉"; exit 1; }
	CFPKG="$(cd -- "$(dirname -- "$CFINIT")/.." && pwd)"
	if [ -f "$CFPKG/Makefile" ]; then
		touch "$CFPKG/Makefile"
	fi
	touch "$CFINIT"
	echo "已关闭 cloudflared 的 procd stderr（$CFINIT）"
else
	echo "::warning::没找到 cloudflared 服务脚本的 stderr 开关，跳过（不影响编译）"
fi

# ---------------------------------------------------------------- 3. Dockerman 提为一级分类
DKMENU="$(find "$DK" -path '*menu.d*' -name 'luci-app-dockerman.json' | head -1)"
[ -n "$DKMENU" ] || { echo "::error::找不到 dockerman 的 menu.d json"; exit 1; }

sed -i 's#admin/services/dockerman#admin/docker#g' "$DKMENU"
sed -i 's#"title": "Dockerman JS"#"title": "Docker"#' "$DKMENU"
sed -i \
	-e 's#"title": "Overview"#"title": "概览"#' \
	-e 's#"title": "Configuration"#"title": "设置"#' \
	-e 's#"title": "Containers"#"title": "容器"#' \
	-e 's#"title": "Images"#"title": "镜像"#' \
	-e 's#"title": "Networks"#"title": "网络"#' \
	-e 's#"title": "Volumes"#"title": "存储卷"#' \
	-e 's#"title": "Events"#"title": "事件"#' "$DKMENU"

grep -q '"admin/docker"' "$DKMENU" || { echo "::error::Docker 没提到一级分类"; exit 1; }
if grep -q 'admin/services/dockerman' "$DKMENU"; then
	echo "::error::菜单里还有残留的 admin/services/dockerman"
	exit 1
fi
grep -q '"title": "Docker"' "$DKMENU" || { echo "::error::Docker 一级标题没改"; exit 1; }
echo "Dockerman 菜单已改到一级分类 admin/docker"

# 让这几个包在本轮 make 里一定会重新打包，不吃旧的构建残留
touch "$CF/Makefile"
if [ -f "$DK/Makefile" ]; then
	touch "$DK/Makefile"
fi

echo "patch-feeds: 完成"
