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
#   4) Dockerman 独立成「服务 → Docker」分类（admin/services/docker，下面保留多个二级分类），
#      二级项中文化；上游用 emoji 当操作图标，这里换成中文文字版 common.js（换文件名也顺手破缓存）。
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

# ---------------------------------------------------------------- 3. Dockerman：留在「服务」下 + 去 emoji
# 口径（用户）：Docker 是「服务」下面的一个分类（admin/services/docker），其下仍然保留
# 概览/设置/容器/镜像/网络/存储卷/事件这些二级分类；页面不要 emoji 图标。
# 上游 Dockerman 的 JS 版把每个操作图标写成 emoji（✂️ ▶️ ⏹️ ❌ …），在墨白这种极简主题里
# 很脏，这里整表换成中文文字，同时换文件名以破浏览器缓存（?v 只跟 luci-base 版本走）。
DKRES="$DK/htdocs/luci-static/resources"
DKMENU="$(find "$DK" -path '*menu.d*' -name 'luci-app-dockerman.json' | head -1)"
[ -n "$DKMENU" ] || { echo "::error::找不到 dockerman 的 menu.d json"; exit 1; }
[ -d "$DKRES/dockerman" ] || { echo "::error::找不到 dockerman 资源目录：$DKRES/dockerman"; exit 1; }

sed -i 's#admin/services/dockerman#admin/services/docker#g' "$DKMENU"
sed -i 's#"admin/docker#"admin/services/docker#g' "$DKMENU"
sed -i 's#"title": "Dockerman JS"#"title": "Docker"#' "$DKMENU"
sed -i \
	-e 's#"title": "Overview"#"title": "概览"#' \
	-e 's#"title": "Configuration"#"title": "设置"#' \
	-e 's#"title": "Containers"#"title": "容器"#' \
	-e 's#"title": "Images"#"title": "镜像"#' \
	-e 's#"title": "Networks"#"title": "网络"#' \
	-e 's#"title": "Volumes"#"title": "存储卷"#' \
	-e 's#"title": "Events"#"title": "事件"#' "$DKMENU"

grep -q '"admin/services/docker"' "$DKMENU" || { echo "::error::Docker 没挂到「服务」下"; exit 1; }
if grep -q '"admin/docker"' "$DKMENU"; then
	echo "::error::菜单里还留着一级分类 admin/docker"
	exit 1
fi
grep -q '"title": "Docker"' "$DKMENU" || { echo "::error::Docker 标题没改"; exit 1; }
echo "Dockerman 菜单已在「服务」下：admin/services/docker"

# 页面里写死的跳转地址一起改，否则页内链接会 404
mapfile -t DKPATH < <(grep -rl 'admin/services/dockerman' "$DKRES" 2>/dev/null || true)
for f in "${DKPATH[@]}"; do
	[ -f "$f" ] || continue
	sed -i 's#admin/services/dockerman#admin/services/docker#g' "$f"
done

# 去 emoji：用 overlay 里改好的 common 覆盖，并让所有视图的 require 指向新文件名
DKC="$ROOT/overlay/luci-app-dockerman/common-$VER.js"
[ -f "$DKC" ] || { echo "::error::缺少去 emoji 的覆盖文件 $DKC"; exit 1; }
cp -f "$DKC" "$DKRES/dockerman/common-$VER.js"
grep -q 'onecloud-fix' "$DKRES/dockerman/common-$VER.js" || { echo "::error::common 覆盖文件缺 onecloud-fix 标记"; exit 1; }
if grep -qP '[\x{1F000}-\x{1FAFF}]|[\x{2600}-\x{27BF}]|[\x{2B00}-\x{2BFF}]' "$DKRES/dockerman/common-$VER.js"; then
	echo "::error::去 emoji 后的 common 里仍有 emoji 残留"
	exit 1
fi

mapfile -t DKREQ < <(grep -rl 'dockerman\.common' "$DKRES" 2>/dev/null || true)
for f in "${DKREQ[@]}"; do
	[ -f "$f" ] || continue
	sed -i "s#dockerman\.common\([^-]\)#dockerman.common-$VER\1#g" "$f"
done
DKREQN="$(grep -rl "dockerman\.common-$VER" "$DKRES" 2>/dev/null | wc -l || true)"
echo "已把 $DKREQN 个视图的 require 指向 dockerman/common-$VER.js"
[ "$DKREQN" -ge 8 ] || { echo "::error::require 改名数量异常：$DKREQN"; exit 1; }

# 让这几个包在本轮 make 里一定会重新打包，不吃旧的构建残留
touch "$CF/Makefile"
if [ -f "$DK/Makefile" ]; then
	touch "$DK/Makefile"
fi

echo "patch-feeds: 完成"
