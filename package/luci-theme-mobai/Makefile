# luci-theme-mobai - OpenWrt / LuCI package Makefile
#
# Drop this directory into an OpenWrt or LuCI buildroot (for example
# package/luci-theme-mobai) and select it in menuconfig under
# LuCI -> Themes -> luci-theme-mobai.
#
# For a standalone build without the OpenWrt SDK, use ./tools/build.sh.

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-theme-mobai

# 版本号来自本目录的 version.mk（tools/build.sh 也读它）。
# 注意必须用 $(CURDIR)：进 OpenWrt 树里编译时上面已经 include 了 rules.mk，
# $(lastword $(MAKEFILE_LIST)) 指向的是 rules.mk 最后 include 的那个文件，
# 于是 $(dir ...) 会解析到 OpenWrt 自己的 include/ 目录，把 OpenWrt 的
# include/version.mk 当成我们的版本文件包含进来——不报错，但 PKG_VERSION 为空，
# 接着 Package 段的 VERSION 字段也跟着空，25.12 的 apk 打包直接 error 停编
# （run #10/#12 就是死在这）。下面再用 ?= 兜一层默认值，双保险。
-include $(CURDIR)/version.mk
PKG_VERSION ?= 1.2.0
PKG_RELEASE ?= 1

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)
PKGARCH:=all

include $(INCLUDE_DIR)/package.mk

define Package/luci-theme-mobai
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=Themes
  TITLE:=Mobai theme for LuCI (sidebar navigation, frosted glass)
  DEPENDS:=+luci-base
  PKGARCH:=all
  # 25.12（apk）要求包元数据里必须有 VERSION 字段，缺了会直接 error 停编。
  # luci.mk 里的写法就是 $(PKG_VERSION)-r$(PKG_RELEASE)，这里照抄。
  VERSION:=$(PKG_VERSION)$(if $(PKG_RELEASE),-r$(PKG_RELEASE))
endef

define Package/luci-theme-mobai/description
  Mobai is a LuCI theme with a collapsible sidebar, light/dark modes,
  frosted-glass surfaces, accordion category navigation and a set of
  modern line icons for network interfaces.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./files/* $(PKG_BUILD_DIR)/
endef

define Build/Compile
endef

define Package/luci-theme-mobai/postinst
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	[ -x /etc/uci-defaults/30_luci-theme-mobai ] && /etc/uci-defaults/30_luci-theme-mobai
	rm -f /etc/uci-defaults/30_luci-theme-mobai
	rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
	[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1
	if [ -x /etc/init.d/mobai-collector ]; then
		/etc/init.d/mobai-collector enable >/dev/null 2>&1
		/etc/init.d/mobai-collector restart >/dev/null 2>&1
	fi
fi
exit 0
endef

define Package/luci-theme-mobai/prerm
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	if [ "$$(uci -q get luci.themes.Mobai)" = "/luci-static/mobai" ]; then
		uci -q delete luci.themes.Mobai
		[ "$$(uci -q get luci.main.mediaurlbase)" = "/luci-static/mobai" ] && \
			uci -q set luci.main.mediaurlbase='/luci-static/bootstrap'
		uci -q commit luci
		rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
		[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1
	fi
fi
exit 0
endef

# 不要用 $(CP) $(PKG_BUILD_DIR)/* $(1)/：打包阶段 PKG_BUILD_DIR 里会生成
# ipkg-all/ apk-all/，把它们一起 cp 会报 "copy a directory into itself"。
# 直接复制本包 files/ 里的静态资源，路径结构完全一致。
define Package/luci-theme-mobai/install
	$(INSTALL_DIR) $(1)/
	$(CP) ./files/. $(1)/
	# $(CP) 保留源文件权限，而本仓库是在 Windows 上提交的，脚本可能没有 +x，
	# 装上后 init.d/uci-defaults 不会执行，这里显式补执行位。
	-find $(1)/etc/init.d $(1)/etc/uci-defaults $(1)/usr/bin $(1)/usr/libexec $(1)/www/cgi-bin -type f -exec chmod 0755 {} +
endef

$(eval $(call BuildPackage,luci-theme-mobai))
