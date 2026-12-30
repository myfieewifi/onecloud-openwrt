# OneCloud OpenWrt

![license](https://img.shields.io/badge/license-MIT-blue)
![platform](https://img.shields.io/badge/platform-Amlogic%20S805%20%2F%20meson8b-informational)
![kernel](https://img.shields.io/badge/kernel-6.12%20LTS-informational)

给一代玩客云（Thunder OneCloud / 老母鸡）用的 **OpenWrt 25.12 精简固件**，把一台闲置的小盒子变成
**旁路由 + 轻量容器宿主**。

系统里只放了四件软件：Nikki（mihomo）透明代理、Docker、cloudflared 隧道、OneCloud 工具（释放内存 / CPU 调频）；
主题只留墨白，内核给足动态调频能力。其它包一律不编，装完不臃肿。

固件成品发布在 [Releases](https://github.com/myfieewifi/onecloud-openwrt/releases)，直接下载刷机即可，
不需要自己编译。

---

## 适配硬件

| 项 | 值 |
| --- | --- |
| 设备 | 玩客云一代（Thunder OneCloud，型号 `thunder,onecloud`） |
| SoC | Amlogic S805（`meson8b`），4× Cortex-A5 @ 96–1536 MHz |
| 内存 / 存储 | 1 GB DDR3 / 8 GB eMMC |
| 网口 | 单千兆口（`eth0`），无 WiFi |
| 平台 | `arm_cortex-a5` + `neon-vfpv4`（32 位 ARM） |
| 引导 | 原厂 u-boot；刷机不替换 bootloader，也不动 MBR |

---

## 特性

- **主题只有墨白**：`luci-theme-mobai` 1.2.0 直接内置（侧边栏 + 玻璃拟态 + 明暗两套），首启即生效，
  没有官方 bootstrap 那一套。
- **Nikki 透明代理**：Nikki + `mihomo-meta`（带 gvisor）+ 中文 LuCI，内核侧带 `kmod-nft-tproxy`、
  `kmod-tun`、`kmod-inet-diag`。默认**关闭**，加好订阅再开。
- **Docker**：`dockerd` / `containerd` / `runc` + Dockerman 管理界面；数据目录预置在 `/opt/docker`，
  日志驱动用 `local`，避免 json-file 把 eMMC 写爆。
- **cloudflared 隧道**：`cloudflared` + LuCI 应用，把内网服务挂到 Cloudflare。
- **CPU 动态调频**：内核 `CPU_FREQ` + `CPUFREQ_DT` + meson8b OPP 13 档，默认 `schedutil`，
  另带 `ondemand` / `powersave` / `userspace`；LuCI 里能选调速器、设频率上限，开机自动恢复。
- **一键释放内存**：`drop_caches`，LuCI 页面和命令行都有。
- **全可写 ext4**：rootfs 是 ext4（不是 squashfs），没有 overlayfs 那层“扩容/合并”的麻烦。

---

## 下载

在 [Releases](https://github.com/myfieewifi/onecloud-openwrt/releases) 里选最新一版，按用途取文件：

| 文件 | 用途 |
| --- | --- |
| `*-sysupgrade.img.gz` | **升级包**：机器上已经是本固件时，LuCI → 系统 → 备份/刷写固件上传 |
| `*-flashkit.tar.gz` | **首刷套件**：从原厂或别的旧固件刷过来用，带校验与回读比对，不碰 u-boot/MBR |
| `*-emmc.burn.img.xz` | **线刷包 / 救砖包**：Amlogic USB Burning Tool 整盘烧写 |
| `*-uImage` `*-dtb` `*-boot.scr` | boot 分区三件套，手工修复用 |
| `*.manifest` | 固件内全部包及版本 |
| `config.buildinfo` | 本次镜像实际使用的 OpenWrt 配置 |
| `feeds.buildinfo` | 上游 OpenWrt core 与各 feed 的 commit |
| `sha256sums` | 所有产物的 SHA-256 |

---

## 刷机

### 一、首刷（当前是原厂或别的系统）

PC 端需要 Python + paramiko：

```bash
pip install paramiko

python flash_onecloud.py --check                 # 只探测分区与设备状态，不写盘
python flash_onecloud.py --kit ./*-flashkit.tar.gz \
    --keep-config --backup-dir /mnt/sda1 --yes
```

流程：校验套件（gzip CRC + `rootfs.sha256`）→ 备份 `/etc/config` 与 `/opt/docker` →
写 boot 三件套到 p1 → `remount,ro` 后把 rootfs 直写 p2 → 回读同长度算 SHA-256 比对 → **一致才重启**。
只写 p1、p2，不碰 MBR 和 p1 前 4 MiB 的 bootloader 区。

设备上也可以用自带的 `onecloud-flash.sh`（同一套逻辑：`--kit … --keep-config --yes`）。

### 二、升级（已经是本固件）

LuCI → 系统 → 备份/刷写固件 → 上传 `*-sysupgrade.img.gz`。
刷写只重写 p1(fat) 与 p2(ext4)，MBR / u-boot 不动。

> **升级会整盘重写 rootfs 分区**：`/etc/config`、`/opt/docker`（镜像和容器）、`/root` 下的数据都会被清掉。
> 升级前先备份到外置盘（或用 `--keep-config` 导出配置），升完再解回去。

### 三、救砖

`*-emmc.burn.img.xz` 解压 → Amlogic USB Burning Tool → 勾「擦除 flash」「擦除 bootloader」→
按主板版本短接 → 上电识别后松开 → 开始烧写。

---

## 默认配置

| 项 | 默认值 | 原因 |
| --- | --- | --- |
| LAN | `192.168.123.23/24`，网关 / DNS 指 `192.168.123.1` | 单网口，整机当**旁路由 / 客户端**，上网走上游主路由 |
| WAN | 预建 `wan` 绑 `eth1`（DHCP） | 单网口没法自己拨号；插 USB 网卡或手机共享即用，没插就保持 down |
| 账号 | `root` / `password` | 首次登录后请立刻改 |
| 时区 | `Asia/Shanghai`，NTP 用阿里 / 腾讯 / cn.pool | 国内可达，不用代理也能对时 |
| zram | 512 MiB，`lz4` | A5 核慢，压缩速度比压缩率更重要 |
| Docker | `data_root=/opt/docker`，`log_driver=local` | 容器和镜像不写满 `/`，日志不滚大 |
| Nikki | 默认 `enabled=0` | 没订阅之前开着只会报错 |
| 流量卸载 | **不开** | 软件 offload 会让已建立的连接绕过 netfilter，直接破坏 fwmark 透明代理 |

首启脚本会写上述默认值，并用 `/etc/config/onecloud` 里的 `initialized` 标记保证
**升级后不会把你改过的设置再冲一遍**。

---

## CPU 调频

不是超频，只是把内核本来就支持、但默认被关掉的动态调频打开：

- 内核配置里 `CONFIG_CPU_FREQ=y`、`CONFIG_CPUFREQ_DT=y`，默认调速器从 `performance` 改为 `schedutil`，
  另外编入 `ondemand` / `powersave` / `userspace`。
- 设备树不用改：`meson8b.dtsi` 自带 13 档频率，板级 DTS 已给 `&cpu0` 挂 `cpu-supply`，`cpufreq-dt` 自动接管。
- 运行时就是标准 sysfs：`/sys/devices/system/cpu/cpu0/cpufreq/`。

命令行（不依赖 LuCI）：

```sh
onecloud-tools status               # key=value：内存、当前频率、可用调速器
onecloud-tools ramfree              # 释放 page cache
onecloud-tools setgov schedutil     # 切调速器
onecloud-tools setfreqmax 1200000   # 频率上限，单位 kHz
```

设置写在 `/etc/config/onecloud-tools`，由 `/etc/init.d/onecloud-tools` 开机恢复
（先切调速器、再写上限；`performance` 下内核锁频，改上限会失败）。

---

## 固件里有什么

| 分类 | 内容 |
| --- | --- |
| 核心 | OpenWrt 25.12，内核 6.12 LTS |
| LuCI | `luci-base`、`luci-mod-admin-full`、`luci-mod-dashboard`、`uhttpd`、中文语言包、`luci-app-firewall`、`luci-app-package-manager` |
| 主题 | `luci-theme-mobai`（唯一主题，未装 bootstrap） |
| 代理 | `nikki` + `mihomo-meta` + `luci-app-nikki`，`kmod-nft-tproxy` / `kmod-nft-socket` / `kmod-tun` / `kmod-inet-diag` |
| 容器 | `docker`、`dockerd`、`containerd`、`runc`、`luci-app-dockerman`（不含 compose） |
| 隧道 | `cloudflared` + `luci-app-cloudflared` |
| 网络 | `firewall4`、`nftables-json`、`dnsmasq-full`、`ip-full`、`kmod-tcp-bbr` |
| 存储 | `block-mount`、`kmod-fs-ext4` / `vfat`、`kmod-usb-core` / `usb-storage`（挂 U 盘用） |
| 内存 | `kmod-zram` + `kmod-lib-lz4` + `zram-swap`（512 MiB） |
| 自研 | `luci-app-onecloud-tools`：释放内存 + 调速器 / 频率上限页面、`onecloud-tools` 命令、init 脚本 |
| 分区 | boot 32 MiB FAT + rootfs 7000 MiB ext4 |

完整包清单看 Release 里的 `*.manifest`。

---

## 已知限制

- **32 位 ARM**：Docker 只能跑 `arm32v7` 镜像，`amd64` / `arm64` 会 `exec format error`。
- **1 GB 内存**：跑两个容器就到头了，zram 只是缓冲，不是扩容。
- **单网口**：要自己拨号得插 USB 网卡（固件已预建 `eth1`）。
- **无 WiFi、无硬件视频加速**：这机器本来就没有。
- **升级会清 rootfs**：`/opt/docker`、`/root`、`/etc/config` 请先备份。
- 用 `performance` 调速器时改频率上限会失败（内核锁频），先切 `schedutil` / `ondemand`。

---

## 致谢与许可

- 上游：[OpenWrt](https://github.com/openwrt/openwrt)、[nikki](https://github.com/nikkinikki-org/OpenWrt-nikki)、
  [u-boot-onecloud](https://github.com/hzyitc/u-boot-onecloud)（bootloader 与 `eMMC.burn.img`）、
  [amlimg](https://github.com/hzyitc/amlimg)（线刷镜像封装）。
- 墨白主题版权归原作者，包内声明的许可是 Apache-2.0；本仓库的胶水脚本与自研 package 采用 MIT，见 [LICENSE](LICENSE)。
- 本仓库保存的是固件配置与本工程自研的组件，镜像版本由维护者构建后发布到 Releases。
- **刷机有风险**：写错 bootloader 分区的操作都会变砖（本工程的脚本刻意不碰那块）。请先备份，风险自担。
