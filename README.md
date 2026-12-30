# OneCloud OpenWrt

![build](https://github.com/myfieewifi/onecloud-openwrt/actions/workflows/build.yml/badge.svg)
![license](https://img.shields.io/badge/license-MIT-blue)
![platform](https://img.shields.io/badge/platform-Amlogic%20S805%20%2F%20meson8b-informational)

给一代玩客云（Thunder OneCloud / 老母鸡，Amlogic S805、4×Cortex-A5、1 GB 内存、8 GB eMMC）
用的 **OpenWrt 25.12 精简固件**，用 GitHub Actions 云端编译，不需要本地搭编译环境。

这个工程只做一件事：把这台小机器变成一个**够用的旁路由 + 轻量容器宿主**。
所以软件只编四件——Nikki（mihomo）透明代理、Docker、cloudflared 隧道、OneCloud 工具（释放内存 / CPU 调频），
主题只留墨白；内核给足动态调频能力。除此之外的包都不编。

> 编译一次约 90–100 分钟（GitHub 免费 runner）。公开仓库跑 Actions 不占用私有库额度。

---

## 适配硬件

| 项 | 值 |
| --- | --- |
| 设备 | 玩客云一代（Thunder OneCloud，型号 `thunder,onecloud`） |
| SoC | Amlogic S805（`meson8b`），4× Cortex-A5 @ 96–1536 MHz |
| 内存 / 存储 | 1 GB DDR3 / 8 GB eMMC |
| 网口 | 单千兆口（`eth0`），无 WiFi |
| 目标平台 | `amlogic/meson8b` → `thunder-onecloud`（`arm_cortex-a5` + `neon-vfpv4`，32 位 ARM） |
| 引导 | 原厂 u-boot（本工程不替换 bootloader，也不动 MBR） |

---

## 特性

- **主题只有墨白**：`luci-theme-mobai` 1.2.0 直接编进固件（侧边栏 + 玻璃拟态 + 明暗两套），
  不再装官方 bootstrap，首启即生效。
- **Nikki 透明代理**：Nikki + `mihomo-meta`（带 gvisor）+ LuCI 中文界面，含 `kmod-nft-tproxy`、
  `kmod-tun`、`kmod-inet-diag`。默认**关闭**，加好订阅再开。
- **Docker**：`dockerd` / `containerd` / `runc` + Dockerman 管理界面；
  数据目录预置在 `/opt/docker`，日志驱动用 `local`（避免 json-file 写爆 eMMC）。
- **cloudflared 隧道**：`cloudflared` + LuCI 应用，用来把内网服务挂到 Cloudflare。
- **CPU 动态调频**：内核 `CPU_FREQ` + `CPUFREQ_DT` + meson8b OPP 13 档，默认调速器 `schedutil`，
  另带 `ondemand` / `powersave` / `userspace`；LuCI 里可选调速器、设频率上限，开机自动恢复。
- **一键释放内存**：`drop_caches`，LuCI 页面和命令行都有。
- **产物齐全**：升级包、线刷包、首刷套件、boot 三件套、包清单、校验和，一次构建全部给出。

---

## 快速开始

1. **Fork 本仓库**（或直接用）。
2. 打开 **Actions → build-onecloud → Run workflow**，按需改三个输入：

| 输入 | 默认 | 说明 |
| --- | --- | --- |
| `lan_ip` | `192.168.123.23` | 固件默认 LAN 地址，账号 `root` / 密码 `password` |
| `rootfs_mb` | `7000` | rootfs 分区大小（MiB），按 8 GB eMMC 留出 boot 与余量；改小会在首启扩容 |
| `repo_branch` | `openwrt-25.12` | OpenWrt 分支。`openwrt-25.12` = 内核 6.12 LTS；`main` 是更新内核，**不保证能编过** |

3. 跑完在 **Releases**（tag `build-<运行号>`）里取产物，或直接下 Actions 的 artifact。

触发方式：改 `config/` `files/` `package/` `target/` `scripts/` `.github/workflows/` 后 push 会自动编；
每月 1 日自动跟一次上游分支。

### 产物怎么选

| 文件 | 用途 |
| --- | --- |
| `*-sysupgrade.img.gz` | **升级包**：机器上已经是本工程固件时，LuCI → 系统 → 备份/刷写固件上传即可 |
| `*-flashkit.tar.gz` | **首刷套件**：从原厂或其它旧固件刷过来用，附带校验与回读比对，不碰 u-boot/MBR |
| `*-emmc.burn.img.xz` | **线刷包 / 救砖包**：Amlogic USB Burning Tool 整盘烧写 |
| `*-uImage` `*-dtb` `*-boot.scr` | boot 分区三件套，手工修复用 |
| `*.manifest` | 固件内所有包及版本 |
| `build.config` | 本次实际使用的 OpenWrt `.config` |
| `sha256sums` | 全部产物的 SHA-256 |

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

设备端也可以用自带的 `onecloud-flash.sh`（同一套逻辑，`--kit … --keep-config --yes`）。

### 二、升级（已经是本工程固件）

LuCI → 系统 → 备份/刷写固件 → 上传 `*-sysupgrade.img.gz`。
`platform.sh` 只重写 p1(fat) 和 p2(ext4)，MBR / u-boot 不动。

> **升级会整盘重写 rootfs 分区**：`/etc/config`、`/opt/docker`（镜像 + 容器）、`/root` 下的数据都会被清掉。
> 升级前把它们备份到外置盘（或 `--keep-config` 先导配置），升完再解回去。

### 三、救砖

`*-emmc.burn.img.xz` 解压 → Amlogic USB Burning Tool → 勾「擦除 flash」「擦除 bootloader」→
按主板版本短接 → 上电识别后松开 → 开始烧写。

---

## 默认为什么这么配

| 项 | 默认值 | 原因 |
| --- | --- | --- |
| LAN | `192.168.123.23/24`，网关/DNS 指 `192.168.123.1` | 单网口，整机当**旁路由/客户端**用，上网走上游主路由 |
| WAN | 预建 `wan` 绑 `eth1`（DHCP） | 单网口没法自己拨号；插 USB 网卡或手机共享即用，没插就保持 down |
| 账号 | `root` / `password` | 首次登录后请立刻改 |
| 时区 | `Asia/Shanghai`，NTP 用阿里/腾讯/cn.pool | 国内可达，不用代理也能对时 |
| zram | 512 MiB，`lz4` | A5 核慢，压缩速度比压缩率重要 |
| Docker | `data_root=/opt/docker`，`log_driver=local` | 容器和镜像不写满 `/`，日志不滚大 |
| Nikki | 默认 `enabled=0` | 没订阅之前开着只会报错 |
| 流量卸载 | **不开** | 软件 offload 会让已建立连接绕过 netfilter，直接破坏 fwmark 透明代理 |

首启脚本 `files/etc/uci-defaults/99-onecloud` 会写上述默认值，并用 `/etc/config/onecloud`
里的 `initialized` 标记保证**升级后不会把你改过的设置再冲一遍**。

---

## CPU 调频说明

不是超频，只是把内核本来就支持、但默认被关掉的动态调频打开：

- `target/linux/amlogic/meson8b/config-6.12`：`CONFIG_CPU_FREQ=y`、`CONFIG_CPUFREQ_DT=y`，
  默认调速器从 `performance` 改为 **`schedutil`**，额外编入 `ondemand` / `powersave` / `userspace`。
- 设备树不用改：`meson8b.dtsi` 自带 13 档频率，板级 DTS 已给 `&cpu0` 挂 `cpu-supply`，`cpufreq-dt` 自动接管。
- 运行时就是标准 sysfs：`/sys/devices/system/cpu/cpu0/cpufreq/`。

命令行（不依赖 LuCI）：

```sh
onecloud-tools status               # key=value：内存、当前频率、可用调速器
onecloud-tools ramfree              # 释放 page cache
onecloud-tools setgov schedutil     # 切调速器
onecloud-tools setfreqmax 1200000   # 频率上限，单位 kHz
```

设置写在 `/etc/config/onecloud-tools`，`/etc/init.d/onecloud-tools` 开机恢复
（顺序是先切调速器、再写上限；`performance` 下内核锁频，改上限会失败）。

构建时有一道硬校验：编完必须能在内核 `.config` 里 grep 到 `CPU_FREQ_DEFAULT_GOV_SCHEDUTIL`、
`CPUFREQ_DT`、`PM_OPP`，少一个直接判失败，避免产出「有页面但根本不降频」的固件。

---

## 固件里到底有什么

| 分类 | 内容 |
| --- | --- |
| 核心 | `openwrt-25.12`（构建时取最新，内核 6.12.y；实测 6.12.122） |
| LuCI | `luci-base`、`luci-mod-admin-full`、`luci-mod-dashboard`、`uhttpd`、中文语言包、`luci-app-firewall`、`luci-app-package-manager` |
| 主题 | `luci-theme-mobai`（唯一主题，bootstrap 已关闭） |
| 代理 | `nikki` + `mihomo-meta` + `luci-app-nikki`、`kmod-nft-tproxy`/`kmod-nft-socket`/`kmod-tun`/`kmod-inet-diag` |
| 容器 | `docker`、`dockerd`、`containerd`、`runc`、`luci-app-dockerman`（不含 compose） |
| 隧道 | `cloudflared` + `luci-app-cloudflared` |
| 网络 | `firewall4`、`nftables-json`、`dnsmasq-full`、`ip-full`、`kmod-tcp-bbr` |
| 存储 | `block-mount`、`kmod-fs-ext4`/`vfat`、`kmod-usb-core`/`usb-storage`（挂 U 盘用） |
| 内存 | `kmod-zram` + `kmod-lib-lz4` + `zram-swap`（512 MiB） |
| 自研 | `luci-app-onecloud-tools`：释放内存 + 调速器/频率上限页面、`onecloud-tools` 命令、init 脚本 |
| 分区 | boot 32 MiB FAT + rootfs 7000 MiB ext4（**不用 squashfs**，全可写，无 overlay） |

完整包清单见每次 Release 里的 `*.manifest`。

---

## 目录结构

```
.github/workflows/build.yml   # 克隆上游 → 叠加 target/files/package → feeds → .config → 校验 → 编译 → 校验内核 → 拆包 → Release
config/
  onecloud.config             # 需要的包（defconfig 补齐依赖）
  feeds.conf                  # packages / luci / nikki 三个 feed
package/
  luci-theme-mobai/           # 墨白主题（本仓库内置，唯一主题）
  luci-app-onecloud-tools/    # 释放内存 + CPU 调频（LuCI 页面 + 命令行 + init）
files/                        # 板级覆盖：banner、sysctl、首启 uci-defaults、apk 源
target/linux/amlogic/         # meson8b 目标：DTS、config-6.12、镜像打包规则、platform.sh
tools/                        # onecloud-flash.sh（设备端）、flash_onecloud.py（PC 端）
scripts/                      # diy-part1.sh（feeds）、diy-part2.sh（LAN/主机名/密码）
```

编译是**叠加层**思路：`openwrt` 主树在 CI 里现克隆，本仓库只提供 target、板级 files、
两个自研 package 和构建脚本，所以上游更新可以直接跟。

---

## 已知限制

- **32 位 ARM**：Docker 只能跑 `arm32v7` 镜像，`amd64`/`arm64` 会 `exec format error`。
- **1 GB 内存**：跑两个容器就到头了，zram 只是缓冲，不是扩容。
- **单网口**：要自己拨号得插 USB 网卡（固件已预建 `eth1`）。
- **无 WiFi、无硬件加速视频**：这机器本来就没有。
- **升级会清 rootfs**：`/opt/docker`、`/root`、`/etc/config` 请先备份。
- **`repo_branch=main`** 会用更新内核，但 target 与部分包未必跟得上，失败率明显更高。
- 用 `performance` 调速器时改频率上限会失败（内核锁频），先切到 `schedutil`/`ondemand`。

---

## 致谢与许可

- 上游：[OpenWrt](https://github.com/openwrt/openwrt)、[nikki](https://github.com/nikkinikki-org/OpenWrt-nikki)、
  [u-boot-onecloud](https://github.com/hzyitc/u-boot-onecloud)（bootloader 与 `eMMC.burn.img`）、
  [amlimg](https://github.com/hzyitc/amlimg)（线刷镜像封装）。
- 墨白主题版权归原作者，包内声明的许可是 Apache-2.0；本仓库的胶水脚本与自研 package 采用 MIT，见 [LICENSE](LICENSE)。
- **刷机有风险**：写错 bootloader 分区的操作都会变砖（本工程的脚本刻意不碰那块）。请先备份，风险自担。
