# luci-app-onecloud-tools
# 释放内存 + CPU 频率调节（玩客云 / meson8b）
# 依赖内核：CPU_FREQ + CPU_FREQ_DT + meson8b OPP 表（本工程 config-6.12 已开）

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-onecloud-tools
PKG_VERSION:=1.0.0
PKG_RELEASE:=1
PKG_LICENSE:=GPL-2.0
PKG_MAINTAINER:=OneCloud firmware

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)
PKGARCH:=all

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-onecloud-tools
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=OneCloud tools (free memory / CPU frequency)
  DEPENDS:=+luci-base
  PKGARCH:=all
endef

define Package/luci-app-onecloud-tools/description
  A small LuCI page for the Thunder OneCloud box: one-click page cache
  release and CPU frequency scaling (governor / max frequency), persisted
  in /etc/config/onecloud-tools and re-applied on every boot.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./files/* $(PKG_BUILD_DIR)/
endef

define Build/Compile
endef

define Package/luci-app-onecloud-tools/install
	$(INSTALL_DIR) $(1)/
	$(CP) $(PKG_BUILD_DIR)/* $(1)/
endef

define Package/luci-app-onecloud-tools/postinst
#!/bin/sh
if [ -z "$${IPKG_INSTROOT}" ]; then
	rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
	[ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd reload >/dev/null 2>&1
	[ -x /etc/init.d/onecloud-tools ] && /etc/init.d/onecloud-tools enable >/dev/null 2>&1
fi
exit 0
endef

$(eval $(call BuildPackage,luci-app-onecloud-tools))
