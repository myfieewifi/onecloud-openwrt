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
  # 25.12（apk）要求包元数据必须带 VERSION 字段，写法与 luci.mk 一致
  VERSION:=$(PKG_VERSION)$(if $(PKG_RELEASE),-r$(PKG_RELEASE))
endef

define Package/luci-app-onecloud-tools/description
  A small LuCI page for the Thunder OneCloud box: one-click page cache
  release and CPU frequency scaling (governor / max frequency), persisted
  in /etc/config/onecloud-tools and re-applied on every boot.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(CP) ./files/. $(PKG_BUILD_DIR)/
endef

define Build/Compile
endef

# 注意：不能用 $(CP) $(PKG_BUILD_DIR)/* $(1)/ —— 打包阶段会在 PKG_BUILD_DIR 里
# 生成 ipkg-all/ apk-all/ 这些临时目录，把它们一起 cp 会导致 "copy a directory
# into itself" 而打包失败。这里直接按目录逐个装。
define Package/luci-app-onecloud-tools/install
	$(INSTALL_DIR) $(1)/etc/config $(1)/etc/init.d
	$(INSTALL_DIR) $(1)/usr/sbin $(1)/usr/share/luci/menu.d $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/onecloud
	$(INSTALL_CONF) $(PKG_BUILD_DIR)/etc/config/onecloud-tools $(1)/etc/config/onecloud-tools
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/etc/init.d/onecloud-tools $(1)/etc/init.d/onecloud-tools
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/usr/sbin/onecloud-tools $(1)/usr/sbin/onecloud-tools
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/usr/share/luci/menu.d/luci-app-onecloud-tools.json $(1)/usr/share/luci/menu.d/
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/usr/share/rpcd/acl.d/luci-app-onecloud-tools.json $(1)/usr/share/rpcd/acl.d/
	# 整个视图目录一次装进去：视图文件带版本号子目录（onecloud/r20260101/…），
	# 逐文件写死路径会在换版本号时再挂一次（run #18 就是这么失败的）
	$(CP) $(PKG_BUILD_DIR)/www/luci-static/resources/view/onecloud/. $(1)/www/luci-static/resources/view/onecloud/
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
