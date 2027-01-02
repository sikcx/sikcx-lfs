#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
APP="$ROOT/lib/comatozze/installer_gui.py"
LAUNCHER="$ROOT/bin/comatozze-installer"
ENGINE="$ROOT/lib/comatozze/installer_engine.py"
[[ -x "$LAUNCHER" ]] || { echo "Comatozze installer launcher must be executable." >&2; exit 1; }
[[ -s "$APP" ]] || { echo "Comatozze GTK installer application is missing." >&2; exit 1; }
[[ -f "$ENGINE" ]] || { echo "Comatozze installation engine is missing." >&2; exit 1; }
PYTHONPYCACHEPREFIX="$TMP/pycache" python -m py_compile "$APP" "$LAUNCHER" "$ENGINE"
python "$ROOT/tests/test-comatozze-install-plan.py"
python "$ROOT/tests/test-comatozze-installer-engine.py"
grep -q 'class Installer(Gtk.Application)' "$APP"
grep -q 'build_plan(self.payload' "$APP"
grep -q 'verify_review(self.plan, fresh_payload' "$APP"
grep -q 'self.run_install(config)' "$APP"
grep -q 'ERASE {self.selected_path}' "$APP"
grep -q 'sudo' "$APP"
grep -Fq 'buffer.insert(buffer.get_end_iter(), line + "\n")' "$APP" || { echo "Installer log must append real newline characters." >&2; exit 1; }
grep -q 'installer_engine.py' "$APP"
grep -Fq 'os.O_EXCL | os.O_NOFOLLOW' "$APP"
grep -Fq 'config_path.unlink(missing_ok=True)' "$APP"
grep -Fq 'config["password"] = ""' "$APP"
grep -Fq '"/usr/bin/python3"' "$APP"
grep -Fq 'installer_gui.py' "$LAUNCHER"
grep -Fq 'installer.log' "$LAUNCHER"
grep -Fq 'kdialog' "$LAUNCHER"
grep -q 'sgdisk' "$ENGINE"
grep -q 'mkfs.fat' "$ENGINE"
grep -q 'mkfs.btrfs' "$ENGINE"
grep -q 'pacstrap' "$ENGINE"
grep -q 'grub-install' "$ENGINE"
grep -Fq 'systemctl", "set-default", "graphical.target' "$ENGINE" || { echo "Installed OS must default to graphical.target." >&2; exit 1; }
grep -q 'validate_target(target, identity_kind, identity_value)' "$ENGINE"
grep -q 'identity_kind not in ("serial", "wwn")' "$ENGINE"
grep -q 'identity_value' "$APP"
PROFILE_SCRIPT="$ROOT/scripts/create-archiso-profile.sh"
bash -n "$PROFILE_SCRIPT"
grep -q 'Install-Comatozze-OS.desktop' "$PROFILE_SCRIPT"
grep -q 'Exec=comatozze-installer' "$PROFILE_SCRIPT"
grep -q 'Install-Comatozze-OS.desktop' "$ENGINE"
grep -q 'Confirm the reviewed target' "$APP"
grep -q 'Create your account' "$APP"
grep -q 'scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)' "$APP"
grep -q 'chmod 0755.*Install-Comatozze-OS.desktop' "$PROFILE_SCRIPT"
[[ "$(grep -Fc "json\\n'" "$PROFILE_SCRIPT")" -eq 1 ]] || { echo "Live installer sudoers rule must end with a real newline and appear exactly once." >&2; exit 1; }
if grep -Eq 'archinstall|wipefs|mkfs\\.|sgdisk|parted|dd if=|sfdisk|partprobe' "$APP"; then
  echo "GTK GUI must delegate disk operations to the guarded engine." >&2
  exit 1
fi
if grep -Eq 'exec sudo archinstall|sudo archinstall' "$ROOT/bin/comatozze-install"; then
  echo "Legacy launcher must not invoke Archinstall." >&2
  exit 1
fi
echo "Comatozze installer GUI, engine and safety checks passed."
