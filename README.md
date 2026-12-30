# 玩客云 → OpenWrt 25.12（墨白主题 · Nikki · Docker · Cloudflared · 调频）GitHub Actions 编译工程

给一代玩客云（Thunder OneCloud，Amlogic S805 / meson8b）自动编译一份**精简**固件：

- **主题只留墨白**（`luci-theme-mobai`，bootstrap 不装）
- **软件只带四件**：Nikki(mihomo) 透明代理、Docker(Dockerman)、cloudflared 隧道、
  **OneCloud 工具**（释放内存 + CPU 频率调节）
- 内核 6.12 LTS，打开 `CPU_FREQ` + `CPUFREQ_DT` + meson8b OPP 表，默认 `schedutil` **动态升降频**

本仓库已按现网那台机器（`192.168.123.23`、单网口、1 GB 内存、eMMC p2 7533 MB）的实测结果
定默认值和刷机路径，不是通用模板。**仓库公开**，Actions 不烧私有库分钟数。

---

## 一、这一版比 build-5 改了什么

| 项 | build-5 | 现在 |
| --- | --- | --- |
| 主题 | 官方 bootstrap，墨白是刷完后手动 `apk add` | **只编墨白**，首启 `mediaurlbase=/luci-static/mobai` |
| CPU 频率 | 内核只编了 `performance`，CPU 钉在 1536 MHz | **schedutil 默认 + ondemand/powersave/userspace**，96–1536 MHz 自动升降 |
| 释放内存 | 没有 | LuCI「系统 → OneCloud 工具」一键 `drop_caches` |
| 调频 UI | 没有 | 同上页面可选调速器 / 频率上限，写 uci，开机自动恢复 |
| 仓库 | 私有 | **公开** |
| 产物 | sysupgrade + flashkit + burn + 三件套 | 同上，Release 说明按「升级包 / 线刷包 / 首刷套件」写清楚 |

---

## 二、CPU 调频到底动了什么

不是改电压表，也不是超频，是把**内核已经支持但被关掉的动态调频**打开：

1. `target/linux/amlogic/meson8b/config-6.12`
   - `CONFIG_CPU_FREQ=y`、`CONFIG_CPUFREQ_DT=y`（原本就有，OpenWrt 默认给 ARM 打开的）
   - 默认调速器从 `CONFIG_CPU_FREQ_DEFAULT_GOV_PERFORMANCE` 改成 **`SCHEDUTIL`**
   - 额外编进 `GOV_ONDEMAND`、`GOV_POWERSAVE`、`GOV_USERSPACE`，只留 `GOV_CONSERVATIVE` 关着
2. 设备树不用改：`meson8b.dtsi` 自带 13 档 `opp-hz`（96 M / 192 M / 312 M / 408 M / 504 M /
   600 M / 720 M / 816 M / 1008 M / 1200 M / 1320 M / 1488 M / **1536 M**），
   `&cpu0 { cpu-supply = <&vcc_core>; }` 由板级 DTS 提供，cpufreq-dt 会自动绑定
3. 运行时接口还是标准 sysfs：`/sys/devices/system/cpu/cpu0/cpufreq/`
   （`scaling_governor` / `scaling_min_freq` / `scaling_max_freq` / `scaling_cur_freq`）

工作流里加了硬校验：编完必须在内核 `.config` 里 grep 到
`CPU_FREQ_DEFAULT_GOV_SCHEDUTIL`、`CPUFREQ_DT`、`PM_OPP`，少一个直接失败，不会出一个「看着有页面其实不降频」的固件。

命令行也能用，不依赖 LuCI：

```sh
onecloud-tools status                # key=value，含内存/频率/可用调速器
onecloud-tools ramfree               # 释放 page cache
onecloud-tools setgov schedutil
onecloud-tools setfreqmax 1200000    # kHz
```

设置落在 `/etc/config/onecloud-tools`，由 `/etc/init.d/onecloud-tools` 开机恢复
（顺序是先切调速器再写上限，否则 `performance` 会锁频写不进去）。

---

## 三、怎么跑

1. fork / 直接用本仓库（main）。
2. **Actions → build-onecloud → Run workflow**，三个输入：

| 输入 | 默认 | 说明 |
| --- | --- | --- |
| `lan_ip` | `192.168.123.23` | 刷完直接能连的地址 |
| `rootfs_mb` | `7000` | 与实测 p2 对齐；改小会触发首启 resize 扩容 |
| `repo_branch` | `openwrt-25.12` | 想试更新内核填 `main`（6.18 线，target 与包 ABI 未必跟得上，失败率更高） |

push 到 `config/`、`files/`、`package/`、`target/`、`scripts/`、`.github/workflows/` 会自动跑；每月 1 日跟一次分支。

### 产物怎么选

| 文件 | 用途 |
| --- | --- |
| `*-sysupgrade.img.gz` | **升级包**：已经是本工程固件的机器，LuCI → 系统 → 备份/刷写固件上传 |
| `*-emmc.burn.img.xz` | **线刷包**：Amlogic USB Burning Tool，勾「擦除 flash + bootloader」，主板 1.0/1.3 短接 |
| `*-flashkit.tar.gz` | **首刷套件**：`flash_onecloud.py --kit` 用，从任意旧固件刷过来，不碰 u-boot/MBR |
| `*-uImage` / `*-dtb` / `*-boot.scr` | boot 分区三件套，手工修复 |
| `*.manifest` / `build.config` / `sha256sums` | 包清单 / 实际 config / 校验和 |

---

## 四、刷机

### 首次（旧固件是 mtd 版，LuCI 升级刷不进去）

```powershell
python -m pip install paramiko
python flash_onecloud.py --check                     # 只检查，不写盘
python flash_onecloud.py --kit .\*-flashkit.tar.gz --keep-config --backup-dir /mnt/sda1 --yes
```

脚本顺序：校验 kit（gzip CRC + `rootfs.sha256`）→ 备份 `/etc/config` 与 `/opt/docker` →
写 p1 三件套 → `remount,ro` 后 rootfs 直写 p2 → 回读同字节数算 sha256 比对 → 一致才 `reboot -f`。
不碰 MBR、p1 前 4 MiB 的 bootloader 区和 p2 之后的空间。

### 以后升级

LuCI → 系统 → 备份/刷写固件，上传 `*-sysupgrade.img.gz`。`platform.sh` 只写 p1(fat) 与 p2(ext4)，
MBR / u-boot 不动。**注意 `/opt/docker` 在 p2 上，整盘重写会清掉镜像与容器**，升级前先备份，
或者把 `data_root` 挪到外置盘。

### 救砖

`*-emmc.burn.img.xz` 解压 → Amlogic USB Burning Tool → 勾「擦除 flash」「擦除 bootloader」→
按主板版本短接 → 上电识别后松开 → 开始。

---

## 五、编了什么

| 项 | 值 |
| --- | --- |
| 核心 | `openwrt-25.12`（克隆时取最新，内核 6.12.y） |
| 目标 | `amlogic/meson8b` → `thunder-onecloud`（arm_cortex-a5 + neon-vfpv4） |
| 主题 | `luci-theme-mobai` 1.2.0（本仓库 `package/`，含 dashboard、玻璃拟态、侧边栏） |
| 代理 | Nikki + mihomo-meta（`with_gvisor`）+ LuCI 中文 |
| 隧道 | cloudflared + luci-app-cloudflared |
| 容器 | docker / dockerd / containerd / runc + luci-app-dockerman（不带 compose） |
| 工具 | `luci-app-onecloud-tools`：释放内存 + 调速器/频率上限，`onecloud-tools` 命令行 |
| 内核 | 6.12 LTS；`CPU_FREQ`、`CPUFREQ_DT`、`PM_OPP`、`THERMAL`、zram-lz4；OPP 13 档 |
| 分区 | boot 32 MiB FAT + rootfs 7000 MiB ext4 |
| 默认 | LAN `192.168.123.23/24`（网关 `.1`），`root`/`password`，Asia/Shanghai，zram 512 MiB lz4 |

首启 `files/etc/uci-defaults/99-onecloud`：时区/NTP、zram、LAN 网关与 DNS、预建 `wan`(eth1)、
启用 dockerd（`/opt/docker`、`log_driver=local`），**Nikki 默认关闭**。

---

## 六、目录

```
.github/workflows/build.yml   # 克隆 → 叠加 target/files/package → feeds → .config → 校验 → 编译 → 校验内核 → 拆包 → Release
config/
  onecloud.config             # 要的包（defconfig 补依赖）
  feeds.conf                  # packages / luci / nikki
package/
  luci-theme-mobai/           # 墨白主题（唯一主题）
  luci-app-onecloud-tools/    # 释放内存 + CPU 调频页面/命令/init
files/                        # 板级覆盖：banner、sysctl、uci-defaults、apk 源
target/linux/amlogic/         # meson8b 目标：DTS、config-6.12、boot/rootfs 打包、platform.sh
tools/                        # onecloud-flash.sh（设备端）、flash_onecloud.py（电脑端）
scripts/                      # diy-part1.sh（feeds）、diy-part2.sh（LAN/主机名/密码）
```

---

## 七、几个实话

- **32 位 ARM 的 Docker 只能跑 `arm32v7` 镜像**，amd64/arm64 会 exec format error。
- **1 GB 内存**：青龙 + 一两个容器就吃紧，zram 512 MiB 在兜；调频对散热和功耗有实际帮助，
  但别指望 `schedutil` 让重负载变快。
- **单网口**：整机只有 eth0，现在是「客户端/旁路由」摆法；要拨号得插 USB 网卡（预置 `eth1`）。
- **刷机会清 `/opt/docker`**，务必先备份。
- `performance` 调速器下改频率上限会失败（内核锁频），先切 `schedutil`/`ondemand`。
- 6.18 内核需要另一套内核补丁，`repo_branch=main` 只是给你试的，不保证能编过。
