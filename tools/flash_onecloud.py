#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
玩客云一代（Amlogic S805 / meson8b）刷机驱动：在电脑上跑，通过 SSH 把固件写进
192.168.123.23 的 eMMC。

设备端干活的脚本是 tools/onecloud-flash.sh（本文件会自动上传它）。
为什么不能像普通路由器那样在 LuCI 里点升级：现网固件（kwrt / shiyu1314 那套）
的 sysupgrade 走 OpenWrt 默认的 mtd 路径，而 S805 没有 MTD（/proc/mtd 是空的），
所以只能按分区 dd。

用法：
  # 1) 先体检，一个字节都不写（含 gzip CRC 校验）
  python flash_onecloud.py --check

  # 2) 带 kit 体检（核对尺寸/校验和），再真刷
  python flash_onecloud.py --kit .\\openwrt-...-flashkit.tar.gz --check
  python flash_onecloud.py --kit .\\openwrt-...-flashkit.tar.gz --keep-config --backup-dir /mnt/sda1 --yes

  # 3) 最保险：配置 + 容器数据 + 整盘快照都备到 USB 盘再刷
  python flash_onecloud.py --kit .\\openwrt-...-flashkit.tar.gz --keep-config \\
      --backup-dir /mnt/sda1 --snapshot-dir /mnt/sda1/snapshots --yes

  # 或让设备自己下载 kit（设备有公网）
  python flash_onecloud.py --kit https://github.com/.../openwrt-...-flashkit.tar.gz --yes

刷写流程：校验 kit → 备份 → 写 p1 三件套 → / 挂只读 → rootfs 直写 p2 →
回读 sha256 比对 → 一致才重启。
"""
import argparse
import hashlib
import os
import sys
import time

try:
    import paramiko
except ImportError:
    sys.exit("缺少 paramiko：python -m pip install paramiko")

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "onecloud-flash.sh")
REMOTE_SCRIPT = "/tmp/onecloud-flash.sh"
REMOTE_KIT = "/tmp/flashkit.tar.gz"


def run_capture(client, cmd, timeout=30):
    _, so, se = client.exec_command(cmd, timeout=timeout)
    out = so.read().decode("utf-8", "replace").strip()
    err = se.read().decode("utf-8", "replace").strip()
    return (out + ("\n[stderr] " + err if err else "")).strip()


def run_stream(client, cmd, timeout=5400):
    chan = client.get_transport().open_session()
    chan.settimeout(timeout)
    chan.exec_command(cmd)
    while True:
        if chan.recv_ready():
            sys.stdout.write(chan.recv(65536).decode("utf-8", "replace"))
            sys.stdout.flush()
        if chan.exit_status_ready():
            while chan.recv_ready():
                sys.stdout.write(chan.recv(65536).decode("utf-8", "replace"))
            rc = chan.recv_exit_status()
            break
        time.sleep(0.2)
    return rc


def sftp_put(sftp, local, remote, label):
    size = os.path.getsize(local)
    print(f"上传 {label} -> {remote} ({size / 1024 / 1024:.1f} MiB)")
    last = [-10.0]

    def cb(done, total):
        pct = done * 100.0 / total if total else 0
        if pct - last[0] >= 10 or done == total:
            last[0] = pct
            print(f"  {pct:5.1f}%  {done / 1024 / 1024:.1f}/{total / 1024 / 1024:.1f} MiB")

    sftp.put(local, remote, callback=cb)


def main():
    ap = argparse.ArgumentParser(description="远程刷玩客云 OpenWrt 固件")
    ap.add_argument("--host", default="192.168.123.23")
    ap.add_argument("--user", default="root")
    ap.add_argument("--password", default="password")
    ap.add_argument("--port", type=int, default=22)
    ap.add_argument("--kit", help="flashkit.tar.gz：http(s) URL 或本机路径")
    ap.add_argument("--keep-config", action="store_true", help="保留 /etc/config 到新固件")
    ap.add_argument("--backup-dir", help="刷前把 /opt/docker 备份到该目录（如 /mnt/sda1）")
    ap.add_argument("--snapshot-dir", help="刷前把整个 rootfs 打包成 tar.gz 存到该目录（慢，可整体回滚）")
    ap.add_argument("--work-dir", help="设备端下载/解包目录（默认 /tmp，不够自动退 /mnt/sda1）")
    ap.add_argument("--no-verify", action="store_true", help="跳过写后回读 sha256 校验（不建议）")
    ap.add_argument("--no-reboot", action="store_true", help="写完不自动重启")
    ap.add_argument("--force-reboot", action="store_true", help="校验失败也重启（不建议）")
    ap.add_argument("--check", action="store_true", help="只体检，不写盘")
    ap.add_argument("--yes", action="store_true", help="真写盘时必须带上")
    ap.add_argument("--sha256", help="本地 kit 的 sha256，用于校验")
    args = ap.parse_args()

    if os.path.isfile(SCRIPT) is False:
        sys.exit(f"找不到同目录的 onecloud-flash.sh: {SCRIPT}")

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    print(f"连接 {args.user}@{args.host}:{args.port} ...")
    client.connect(args.host, args.port, args.user, args.password,
                   timeout=15, allow_agent=False, look_for_keys=False)
    print(run_capture(client, "cat /etc/openwrt_release | head -6; cat /proc/sys/kernel/osrelease"))

    sftp = client.open_sftp()
    sftp_put(sftp, SCRIPT, REMOTE_SCRIPT, "刷机脚本")
    sftp.chmod(REMOTE_SCRIPT, 0o755)

    remote_kit = ""
    if args.kit and args.kit.lower().startswith(("http://", "https://")):
        remote_kit = args.kit          # 让设备自己下载（设备走网关有公网）
    elif args.kit:
        local = os.path.abspath(args.kit)
        if not os.path.isfile(local):
            sys.exit(f"本地 kit 不存在: {local}")
        if args.sha256:
            h = hashlib.sha256()
            with open(local, "rb") as f:
                for chunk in iter(lambda: f.read(1 << 20), b""):
                    h.update(chunk)
            if h.hexdigest() != args.sha256.lower():
                sys.exit("sha256 不匹配，拒绝刷入")
            print("sha256 校验通过")
        remote_kit = REMOTE_KIT
        sftp_put(sftp, local, remote_kit, "kit")

    cmd = ["sh", REMOTE_SCRIPT]
    if remote_kit:
        cmd += ["--kit", f"'{remote_kit}'"]
    if args.keep_config:
        cmd.append("--keep-config")
    if args.backup_dir:
        cmd += ["--backup-dir", f"'{args.backup_dir}'"]
    if args.snapshot_dir:
        cmd += ["--snapshot-dir", f"'{args.snapshot_dir}'"]
    if args.work_dir:
        cmd += ["--work-dir", f"'{args.work_dir}'"]
    if args.no_verify:
        cmd.append("--no-verify")
    if args.no_reboot:
        cmd.append("--no-reboot")
    if args.force_reboot:
        cmd.append("--force-reboot")
    if args.check:
        cmd.append("--check")
    elif args.yes:
        cmd.append("--yes")
    else:
        sys.exit("真写盘请加 --yes（会覆盖 eMMC 的 boot / rootfs 两个分区）")

    line = " ".join(cmd)
    print("\n执行：", line)
    rc = run_stream(client, line)
    print(f"\n设备端退出码: {rc}")

    sftp.close()
    client.close()
    if rc == 0 and not args.check:
        print(f"\n写入完成并重启。等 60~90 秒后访问 http://{args.host}/ （root/password）")
        print("容器数据在 --backup-dir 里，恢复：tar xzf opt-docker-*.tar.gz -C /opt && /etc/init.d/dockerd restart")
    elif rc == 2:
        print("\n写后 sha256 校验失败，脚本已停在重启前，没有重启设备。")
        print("建议：重跑一次；或先 --no-reboot 刷入，再手动比对。")
    return rc


if __name__ == "__main__":
    sys.exit(main())
