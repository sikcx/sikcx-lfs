#!/usr/bin/env python3
"""Comatozze OS UEFI clean-disk installation engine.

Destructive operations are gated by a fresh lsblk scan and an exact target phrase.
This engine supports clean-drive UEFI installs only. Never use on production disks
until the disposable-VM install test suite has passed.
"""
from __future__ import annotations
import argparse
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

class InstallError(RuntimeError):
    pass


_INSTALLER_MOUNTED = False


def cleanup_installer_mounts():
    """Unmount /mnt only when this installer process mounted it; fail if cleanup fails."""
    global _INSTALLER_MOUNTED
    if not _INSTALLER_MOUNTED:
        return
    if not shutil.which("umount") or not shutil.which("findmnt"):
        raise InstallError("Cannot verify installer mount cleanup; umount/findmnt is unavailable.")
    mounted = subprocess.run(
        ["findmnt", "-rn", "/mnt"], capture_output=True, text=True, check=False
    )
    if mounted.returncode not in (0, 1):
        raise InstallError("Could not determine whether installer-owned /mnt mounts remain.")
    if mounted.returncode == 0:
        result = subprocess.run(
            ["umount", "-R", "/mnt"], capture_output=True, text=True, check=False
        )
        if result.returncode:
            detail = (result.stdout + result.stderr).strip()
            raise InstallError("Failed to unmount installer-owned /mnt mounts" +
                               (f": {detail}" if detail else "."))
    remaining = subprocess.run(
        ["findmnt", "-rn", "/mnt"], capture_output=True, text=True, check=False
    )
    if remaining.returncode != 1:
        raise InstallError("Installer-owned /mnt mounts remain or mount state cannot be verified.")
    _INSTALLER_MOUNTED = False

def run(argv, *, input_text=None):
    print("+ " + " ".join(str(x) for x in argv), flush=True)
    p = subprocess.run(argv, input=input_text, text=True, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, check=False)
    if p.stdout:
        print(p.stdout, flush=True)
    if p.returncode:
        raise InstallError(f"Command failed ({p.returncode}): {argv[0]}")
    return p.stdout

def check_secure_boot(efivars_path=Path("/sys/firmware/efi/efivars")):
    """Require a readable SecureBoot EFI variable and reject enabled Secure Boot."""
    root = Path(efivars_path)
    if not root.is_dir():
        raise InstallError("Cannot verify Secure Boot state; EFI variables are unavailable.")
    variables = list(root.glob("SecureBoot-*"))
    if len(variables) != 1:
        raise InstallError("Cannot uniquely verify Secure Boot state; refusing this unsigned development install.")
    try:
        data = variables[0].read_bytes()
    except OSError as exc:
        raise InstallError("Cannot read Secure Boot state; refusing this unsigned development install.") from exc
    if len(data) < 5:
        raise InstallError("Secure Boot EFI variable is malformed; refusing to continue.")
    if data[4] == 1:
        raise InstallError("Secure Boot is enabled. Disable Secure Boot in firmware before installing this unsigned development build.")
    return False


def inventory():
    raw = run(["lsblk", "--json", "--bytes", "--output",
               "NAME,PATH,SIZE,TYPE,MODEL,SERIAL,WWN,MAJ:MIN,RM,RO,FSTYPE,MOUNTPOINTS"])
    return json.loads(raw)

def descendants(d):
    yield d
    for c in d.get("children") or []:
        yield from descendants(c)

def _device_has_holders(item, sysfs_root=Path("/sys/dev/block")):
    """Fail closed if the kernel reports another device stacked on this device."""
    major_minor = str(item.get("maj:min") or "")
    if not re.fullmatch(r"\d+:\d+", major_minor):
        raise InstallError("Kernel device identity is missing; refusing to erase an unverifiable disk.")
    holders = sysfs_root / major_minor / "holders"
    try:
        return any(holders.iterdir())
    except OSError as exc:
        raise InstallError("Could not verify block-device holders; refusing to erase this disk.") from exc

def validate_target(path, identity_kind, identity_value):
    if not re.fullmatch(r"/dev/[A-Za-z0-9._+-]+", path or ""):
        raise InstallError("Target must be a canonical whole-disk /dev path.")
    data = inventory()
    matches = [d for d in data.get("blockdevices", [])
               if d.get("type") == "disk" and d.get("path") == path]
    if len(matches) != 1:
        raise InstallError("Selected disk is no longer uniquely present.")
    disk = matches[0]
    if identity_kind not in ("serial", "wwn"):
        raise InstallError("A hardware serial or WWN is required to identify the target disk.")
    identity_value = str(identity_value or "").strip()
    if not identity_value:
        raise InstallError("The selected disk has no stable hardware identity.")
    identity_matches = [d for d in data.get("blockdevices", [])
                        if d.get("type") == "disk" and str(d.get(identity_kind) or "").strip() == identity_value]
    if len(identity_matches) != 1:
        raise InstallError("Disk hardware identity is missing or duplicated; refusing an ambiguous target.")
    if str(disk.get(identity_kind) or "").strip() != identity_value:
        raise InstallError("The selected disk hardware identity changed; refusing to continue.")
    if disk.get("rm") not in (False, 0, "0", "false"):
        raise InstallError("Removable disks are blocked.")
    if disk.get("ro") not in (False, 0, "0", "false"):
        raise InstallError("Read-only disks are blocked.")
    size = int(disk.get("size") or 0)
    if size < 20 * 1024**3:
        raise InstallError("Disk is below the 20 GiB minimum.")
    for item in descendants(disk):
        if _device_has_holders(item):
            raise InstallError("Disk or one of its partitions is backing another active device; refusing to erase it.")
        mounts = item.get("mountpoints") or []
        if isinstance(mounts, str):
            mounts = [mounts]
        if any(m for m in mounts if str(m).strip()):
            raise InstallError("Disk or one of its partitions is mounted; refusing to continue.")
        if str(item.get("fstype") or "").lower() == "swap":
            raise InstallError("Disk contains a swap partition; refusing to erase it.")
    if shutil.which("swapon"):
        active_swap = subprocess.run(["swapon", "--show=NAME", "--noheadings"],
                                     capture_output=True, text=True, check=False).stdout.splitlines()
        disk_paths = {str(x.get("path") or "") for x in descendants(disk)}
        if any(path.strip() in disk_paths for path in active_swap):
            raise InstallError("Disk is active swap; refusing to erase it.")
    return disk

def verify_block_device_node(path, expected_major_minor):
    """Confirm the current /dev node is the exact block device seen in lsblk."""
    try:
        node = os.stat(path, follow_symlinks=False)
    except OSError as exc:
        raise InstallError("Target device node disappeared or cannot be inspected.") from exc
    if not stat.S_ISBLK(node.st_mode):
        raise InstallError("Target path is not a block-device node; refusing destructive operations.")
    actual = f"{os.major(node.st_rdev)}:{os.minor(node.st_rdev)}"
    if not re.fullmatch(r"\d+:\d+", str(expected_major_minor or "")) or actual != expected_major_minor:
        raise InstallError("Target device node identity changed; refusing destructive operations.")
    return actual


def revalidate_destructive_target(path, identity_kind, identity_value, expected_major_minor):
    """Re-scan hardware identity and verify the device node immediately before a write."""
    disk = validate_target(path, identity_kind, identity_value)
    if str(disk.get("maj:min") or "") != str(expected_major_minor or ""):
        raise InstallError("Target kernel device identity changed; refusing destructive operations.")
    verify_block_device_node(path, expected_major_minor)
    return disk


def verify_partition_device_node(path, expected_parent_major_minor, expected_partition_number,
                                sysfs_root=Path("/sys/dev/block")):
    """Verify a partition node belongs to the selected disk and has the expected number."""
    try:
        node = os.stat(path, follow_symlinks=False)
    except OSError as exc:
        raise InstallError("Target partition node disappeared or cannot be inspected.") from exc
    if not stat.S_ISBLK(node.st_mode):
        raise InstallError("Target partition path is not a block-device node.")
    actual = f"{os.major(node.st_rdev)}:{os.minor(node.st_rdev)}"
    try:
        device_dir = (sysfs_root / actual).resolve(strict=True)
        partition_number = int((device_dir / "partition").read_text().strip())
        parent_major_minor = (device_dir.parent / "dev").read_text().strip()
    except (OSError, ValueError) as exc:
        raise InstallError("Could not verify target partition ancestry in kernel sysfs.") from exc
    if partition_number != expected_partition_number:
        raise InstallError("Target partition number changed; refusing to format it.")
    if parent_major_minor != expected_parent_major_minor:
        raise InstallError("Target partition no longer belongs to the selected disk; refusing to format it.")
    return actual


def validate_config(c):
    username = c.get("username", "")
    hostname = c.get("hostname", "")
    password = c.get("password", "")
    if not re.fullmatch(r"[a-z_][a-z0-9_-]{0,30}", username):
        raise InstallError("Username must be 1–31 lowercase Linux account characters.")
    if username in {"root", "bin", "daemon", "mail", "ftp", "http", "nobody", "systemd-network", "systemd-resolve"}:
        raise InstallError("That username is reserved by the operating system.")
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9-]{0,62}", hostname):
        raise InstallError("Hostname is invalid.")
    if not isinstance(password, str) or len(password) < 10 or "\n" in password or ":" in password:
        raise InstallError("Password must be at least 10 characters and contain no newline or colon.")
    timezone = c.get("timezone", "Australia/Melbourne")
    if not re.fullmatch(r"[A-Za-z0-9_+./-]{1,80}", timezone) or ".." in timezone:
        raise InstallError("Timezone value is invalid.")
    if not Path("/usr/share/zoneinfo", timezone).is_file():
        raise InstallError("Selected timezone is not present in the live image.")
    return username, hostname, password, timezone

def enable_multilib(config_path):
    """Enable Arch's multilib repository atomically for Steam/32-bit packages."""
    path = Path(config_path)
    try:
        content = path.read_text()
    except OSError as exc:
        raise InstallError(f"Could not read pacman configuration: {path}") from exc

    active = re.search(r"(?ms)^\[multilib\][^\[]*(?=^\[|\Z)", content)
    if active:
        if not re.search(r"(?m)^Include\s*=\s*/etc/pacman.d/mirrorlist\s*$", active.group()):
            raise InstallError(f"Multilib is enabled but has no standard mirrorlist include: {path}")
        return False

    commented = re.search(
        r"(?m)^#\[multilib\][ \t]*\r?\n(?P<body>(?:#[^\r\n]*(?:\r?\n|$))+)",
        content,
    )
    if commented:
        body = re.sub(r"(?m)^#", "", commented.group("body"))
        updated = content[:commented.start()] + "[multilib]\n" + body + content[commented.end():]
    else:
        updated = content.rstrip() + "\n\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n"

    temporary_name = None
    try:
        original = path.stat()
        fd, temporary_name = tempfile.mkstemp(
            prefix=f".{path.name}.comatozze-", dir=str(path.parent)
        )
        os.fchown(fd, original.st_uid, original.st_gid)
        os.fchmod(fd, stat.S_IMODE(original.st_mode))
        with os.fdopen(fd, "w") as handle:
            handle.write(updated)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary_name, path)
        temporary_name = None
        directory_fd = os.open(path.parent, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
        try:
            os.fsync(directory_fd)
        finally:
            os.close(directory_fd)
    except OSError as exc:
        raise InstallError(f"Could not safely enable multilib in {path}") from exc
    finally:
        if temporary_name is not None:
            try:
                os.unlink(temporary_name)
            except FileNotFoundError:
                pass
    return True


def install(c):
    if os.geteuid() != 0:
        raise InstallError("Installer engine must run as root.")
    if not Path("/sys/firmware/efi").exists():
        raise InstallError("This installer build supports UEFI boot only.")
    check_secure_boot()
    if shutil.which("findmnt") and subprocess.run(["findmnt", "-rn", "/mnt"], capture_output=True).returncode == 0:
        raise InstallError("/mnt is already mounted; refusing to interfere with an existing mount.")
    target = c.get("target")
    identity_kind = str(c.get("identity_kind") or "")
    identity_value = str(c.get("identity_value") or "")
    disk = validate_target(target, identity_kind, identity_value)
    username, hostname, password, timezone = validate_config(c)
    expected = f"ERASE {target} {identity_kind}:{identity_value}"
    if c.get("confirmation") != expected:
        raise InstallError("Destructive confirmation did not match the exact disk identity.")
    required = ["sgdisk", "partprobe", "udevadm", "mkfs.fat", "mkfs.btrfs",
                "btrfs", "mount", "umount", "findmnt", "swapon", "pacstrap",
                "genfstab", "arch-chroot", "grub-install", "grub-mkconfig",
                "useradd", "chpasswd", "passwd", "systemctl", "ln"]
    missing = [x for x in required if not shutil.which(x)]
    if missing:
        raise InstallError("Live image is missing installer tools: " + ", ".join(missing))
    print(f"TARGET: {target} | {disk.get('model') or 'Unknown model'} | {int(disk['size'])/1024**3:.1f} GiB", flush=True)
    # Bind every destructive phase to the same kernel device identity. Re-scan
    # lsblk and verify the live /dev node immediately before each write.
    expected_major_minor = str(disk.get("maj:min") or "")
    if not re.fullmatch(r"\d+:\d+", expected_major_minor):
        raise InstallError("Kernel device identity is unavailable; refusing to erase this disk.")
    revalidate_destructive_target(target, identity_kind, identity_value, expected_major_minor)
    run(["sgdisk", "--zap-all", target])
    revalidate_destructive_target(target, identity_kind, identity_value, expected_major_minor)
    run(["sgdisk", "--clear", "--new=1:1MiB:+1GiB", "--typecode=1:EF00",
         "--change-name=1:Comatozze-EFI", "--new=2:0:0", "--typecode=2:8300",
         "--change-name=2:Comatozze-root", target])
    run(["partprobe", target])
    run(["udevadm", "settle"])
    if re.search(r"(nvme|mmcblk)", target):
        esp, root = target + "p1", target + "p2"
    else:
        esp, root = target + "1", target + "2"
    revalidate_destructive_target(target, identity_kind, identity_value, expected_major_minor)
    verify_partition_device_node(esp, expected_major_minor, 1)
    run(["mkfs.fat", "-F32", "-n", "COMATOZZE_EFI", esp])
    revalidate_destructive_target(target, identity_kind, identity_value, expected_major_minor)
    verify_partition_device_node(root, expected_major_minor, 2)
    run(["mkfs.btrfs", "-f", "-L", "COMATOZZE", root])
    run(["mount", root, "/mnt"])
    global _INSTALLER_MOUNTED
    _INSTALLER_MOUNTED = True
    for subvol in ("@", "@home", "@log", "@cache"):
        run(["btrfs", "subvolume", "create", f"/mnt/{subvol}"])
    run(["umount", "/mnt"])
    run(["mount", "-o", "noatime,compress=zstd,subvol=@",
         root, "/mnt"])
    for mountpoint, subvol in (("home", "@home"), ("var/log", "@log"), ("var/cache", "@cache")):
        Path("/mnt", mountpoint).mkdir(parents=True, exist_ok=True)
        run(["mount", "-o", f"noatime,compress=zstd,subvol={subvol}", root,
             f"/mnt/{mountpoint}"])
    Path("/mnt/boot").mkdir(exist_ok=True)
    run(["mount", esp, "/mnt/boot"])
    packages = ["base", "linux", "linux-firmware", "btrfs-progs", "grub",
                "efibootmgr", "dosfstools", "networkmanager", "sudo",
                "plasma-desktop", "plasma-workspace", "plasma-nm", "plasma-pa",
                "lightdm", "lightdm-gtk-greeter", "pipewire", "pipewire-pulse",
                "wireplumber", "bluez", "bluez-utils", "firewalld",
                "power-profiles-daemon", "zram-generator", "konsole", "dolphin",
                "ark", "kate"]
    profile = Path("/usr/share/comatozze/packages.x86_64")
    if profile.is_file():
        for line in profile.read_text().splitlines():
            name = line.strip()
            if name and not name.startswith("#") and re.fullmatch(r"[A-Za-z0-9@._+-]+", name):
                packages.append(name)
    packages = list(dict.fromkeys(packages))
    # Enable multilib in the live pacman configuration before pacstrap so Steam
    # and 32-bit graphics libraries can resolve during the actual disk install.
    enable_multilib(Path("/etc/pacman.conf"))
    run(["pacstrap", "-K", "/mnt", *packages])
    # Keep multilib enabled on the installed system for future Steam/runtime updates.
    enable_multilib(Path("/mnt/etc/pacman.conf"))
    # Carry the Comatozze first-party tools and desktop launchers into the installed OS.
    Path("/mnt/usr/local/bin").mkdir(parents=True, exist_ok=True)
    for source in Path("/usr/local/bin").glob("comatozze*"):
        if source.is_file():
            shutil.copy2(source, Path("/mnt/usr/local/bin") / source.name)
    for source_dir in (Path("/usr/local/lib/comatozze"),):
        if source_dir.is_dir():
            shutil.copytree(source_dir, Path("/mnt/usr/local/lib/comatozze"), dirs_exist_ok=True)
    for source_dir, target_dir in (
        (Path("/usr/share/applications"), Path("/mnt/usr/share/applications")),
        (Path("/usr/share/desktop-directories"), Path("/mnt/usr/share/desktop-directories")),
        (Path("/etc/xdg/menus"), Path("/mnt/etc/xdg/menus")),
        (Path("/usr/share/icons"), Path("/mnt/usr/share/icons")),
        (Path("/usr/share/wallpapers"), Path("/mnt/usr/share/wallpapers")),
        (Path("/usr/lib/systemd/user"), Path("/mnt/usr/lib/systemd/user")),
    ):
        if source_dir.is_dir():
            target_dir.mkdir(parents=True, exist_ok=True)
            for source in source_dir.glob("comatozze*"):
                if source.is_dir():
                    shutil.copytree(source, target_dir / source.name, dirs_exist_ok=True)
                elif source.is_file():
                    shutil.copy2(source, target_dir / source.name)
    source_commit = Path("/usr/share/comatozze/source-commit")
    if source_commit.is_file():
        Path("/mnt/usr/share/comatozze").mkdir(parents=True, exist_ok=True)
        shutil.copy2(source_commit, "/mnt/usr/share/comatozze/source-commit")
    skel = Path("/etc/skel")
    if skel.is_dir():
        shutil.copytree(skel, "/mnt/etc/skel", dirs_exist_ok=True)
    zram = Path("/etc/systemd/zram-generator.conf")
    if zram.is_file():
        Path("/mnt/etc/systemd").mkdir(parents=True, exist_ok=True)
        shutil.copy2(zram, "/mnt/etc/systemd/zram-generator.conf")
    identity = Path("/usr/local/lib/comatozze/install-comatozze-identity.sh")
    if identity.is_file():
        run(["bash", str(identity), "/mnt"])
    fstab = run(["genfstab", "-U", "/mnt"])
    Path("/mnt/etc").mkdir(exist_ok=True)
    Path("/mnt/etc/fstab").write_text(fstab)
    Path("/mnt/etc/hostname").write_text(hostname + "\n")
    Path("/mnt/etc/locale.gen").write_text("en_AU.UTF-8 UTF-8\nen_US.UTF-8 UTF-8\n")
    Path("/mnt/etc/locale.conf").write_text("LANG=en_AU.UTF-8\n")
    Path("/mnt/etc/vconsole.conf").write_text("KEYMAP=us\n")
    Path("/mnt/etc/timezone").write_text(timezone + "\n")
    run(["arch-chroot", "/mnt", "ln", "-sf", f"/usr/share/zoneinfo/{timezone}", "/etc/localtime"])
    run(["arch-chroot", "/mnt", "locale-gen"])
    run(["arch-chroot", "/mnt", "useradd", "-m", "-G", "wheel,audio,video,storage,optical", "-s", "/bin/bash", username])
    run(["arch-chroot", "/mnt", "chpasswd"], input_text=f"{username}:{password}\n")
    run(["arch-chroot", "/mnt", "passwd", "-l", "root"])
    sudoers = Path("/mnt/etc/sudoers.d")
    sudoers.mkdir(parents=True, exist_ok=True)
    (sudoers / "10-wheel").write_text("%wheel ALL=(ALL:ALL) ALL\n")
    (sudoers / "10-wheel").chmod(0o440)
    # Remove both live-only installer launchers before the installed account is created.
    # The desktop shortcut is copied from /etc/skel by useradd, so remove it there too.
    (Path("/mnt/usr/share/applications/comatozze-installer.desktop")).unlink(missing_ok=True)
    (Path("/mnt/usr/local/bin/comatozze-installer")).unlink(missing_ok=True)
    (Path("/mnt/etc/skel/Desktop/Install-Comatozze-OS.desktop")).unlink(missing_ok=True)
    run(["arch-chroot", "/mnt", "systemctl", "enable", "NetworkManager", "lightdm",
         "bluetooth", "firewalld", "power-profiles-daemon", "systemd-timesyncd"])
    run(["arch-chroot", "/mnt", "systemctl", "set-default", "graphical.target"])
    run(["arch-chroot", "/mnt", "grub-install", "--target=x86_64-efi",
         "--efi-directory=/boot", "--bootloader-id=Comatozze", "--removable", "--recheck"])
    run(["arch-chroot", "/mnt", "grub-mkconfig", "-o", "/boot/grub/grub.cfg"])
    run(["umount", "-R", "/mnt"])
    _INSTALLER_MOUNTED = False
    print("INSTALLATION COMPLETE. Review the log, then reboot and remove the live USB.", flush=True)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    args = parser.parse_args()
    path = Path(args.config)
    failures = []
    try:
        c = json.loads(path.read_text())
        install(c)
    except (OSError, ValueError, InstallError, subprocess.SubprocessError) as exc:
        failures.append(("INSTALLATION FAILED", exc))
    try:
        # Clean up only mounts created by this installer. Never unmount a
        # pre-existing /mnt supplied by the live session or another process.
        cleanup_installer_mounts()
    except (OSError, InstallError, subprocess.SubprocessError) as exc:
        failures.append(("INSTALLER CLEANUP FAILED", exc))
    finally:
        # Config may contain the account password; always attempt removal,
        # even when installation and mount cleanup both fail.
        try:
            path.unlink()
        except FileNotFoundError:
            pass
        except OSError as exc:
            failures.append(("SENSITIVE CONFIG CLEANUP FAILED", exc))
    if failures:
        for label, exc in failures:
            print(f"{label}: {exc}", file=sys.stderr, flush=True)
        sys.exit(1)

if __name__ == "__main__":
    main()
