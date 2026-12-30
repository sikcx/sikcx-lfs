#!/usr/bin/python3
"""Comatozze OS graphical UEFI clean-drive installer."""
import json
import shutil
import subprocess
import sys
from pathlib import Path
import os
import threading

import gi
gi.require_version("Gtk", "4.0")
from gi.repository import Gdk, Gio, GLib, Gtk

for candidate in (Path("/usr/local/lib/comatozze"), Path(__file__).resolve().parents[1] / "lib"):
    if candidate.is_dir():
        sys.path.insert(0, str(candidate))

try:
    from comatozze.installer_plan import (
        PlanError, build_plan, inspect_targets, load_lsblk_json,
        review_phrase, verify_review
    )
except ImportError:
    from installer_plan import (
        PlanError, build_plan, inspect_targets, load_lsblk_json,
        review_phrase, verify_review
    )


CSS = """
window, .background { background: #080a0d; color: #f4f7f5; }
.app-shell { background: #080a0d; }
.sidebar { background: #0d1115; border-right: 1px solid #202a2c; padding: 28px 22px; }
.brand-mark { background: #b7ff4a; color: #10150a; border-radius: 14px; font-size: 22px; font-weight: 900; padding: 10px 14px; }
.brand-name { font-size: 20px; font-weight: 900; letter-spacing: 1.4px; }
.brand-caption { color: #89969a; font-size: 11px; letter-spacing: 2px; }
.step { color: #879397; padding: 12px 10px; border-radius: 10px; }
.step-active { color: #d8ff9b; background: #1b2818; border: 1px solid #3c5b2b; }
.step-number { color: #b7ff4a; font-weight: 900; }
.hero { font-size: 34px; font-weight: 850; letter-spacing: -1px; }
.subhero { color: #9aa7aa; font-size: 14px; }
.section-title { font-size: 17px; font-weight: 750; }
.surface-card { background: #11171a; border: 1px solid #263236; border-radius: 16px; padding: 18px; }
.surface-card-selected { background: #172019; border: 1px solid #b7ff4a; border-radius: 16px; padding: 18px; }
.disk-title { font-size: 15px; font-weight: 750; }
.disk-meta { color: #91a0a3; font-size: 12px; }
.pill { background: #1c2a1b; color: #caff8b; border-radius: 999px; padding: 5px 10px; font-size: 11px; font-weight: 800; }
.warning-card { background: #211b10; border: 1px solid #6a4b20; border-radius: 12px; padding: 14px; color: #f1d49c; }
.success-text { color: #b7ff4a; font-weight: 800; }
.muted { color: #8c999d; }
button { background: #172024; color: #f4f7f5; border: 1px solid #334247; border-radius: 10px; padding: 10px 16px; }
button:hover { background: #233137; border-color: #b7ff4a; }
button.suggested-action { background: #b7ff4a; color: #10150a; border: 0; font-weight: 900; }
button.suggested-action:hover { background: #ceff83; }
dropdown, entry { background: #11171a; color: #f4f7f5; border: 1px solid #334247; border-radius: 9px; padding: 6px; }
separator { background: #253034; }
"""


def load_css():
    display = Gdk.Display.get_default()
    if display is None:
        return
    provider = Gtk.CssProvider()
    provider.load_from_data(CSS.encode("utf-8"))
    Gtk.StyleContext.add_provider_for_display(
        display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
    )


def read_inventory():
    if not shutil.which("lsblk"):
        raise PlanError("lsblk is not installed in this live environment.")
    command = ["lsblk", "--json", "--bytes", "--output",
               "NAME,PATH,SIZE,TYPE,MODEL,TRAN,SERIAL,WWN,MAJ:MIN,RM,RO,FSTYPE,MOUNTPOINTS"]
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=10, check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise PlanError("Storage inspection failed: " + str(exc)) from exc
    if result.returncode:
        raise PlanError(result.stderr.strip() or "lsblk could not inspect storage.")
    payload = load_lsblk_json(result.stdout)
    return payload, inspect_targets(payload)


def gib(value):
    return f"{int(value) / (1024 ** 3):.1f} GiB"


def system_preflight():
    """Collect read-only host checks useful before planning an installation."""
    cpu = "CPU details unavailable"
    try:
        for line in Path("/proc/cpuinfo").read_text(errors="replace").splitlines():
            if line.lower().startswith(("model name", "hardware")) and ":" in line:
                cpu = line.split(":", 1)[1].strip()
                break
    except OSError:
        pass
    memory = "Memory details unavailable"
    try:
        for line in Path("/proc/meminfo").read_text().splitlines():
            if line.startswith("MemTotal:"):
                memory = f"{int(line.split()[1]) / 1024 / 1024:.1f} GiB RAM"
                break
    except (OSError, ValueError, IndexError):
        pass
    firmware = "UEFI" if Path("/sys/firmware/efi").exists() else "Legacy BIOS"
    network = "Network status unavailable"
    if shutil.which("nmcli"):
        try:
            result = subprocess.run(["nmcli", "-t", "-f", "STATE", "general"],
                                    capture_output=True, text=True, timeout=4, check=False)
            if result.returncode == 0:
                state = result.stdout.strip().lower()
                network = "Connected" if state == "connected" else state.replace("-", " ").title()
        except (OSError, subprocess.TimeoutExpired):
            pass
    return [("Processor", cpu), ("Memory", memory),
            ("Booted in", firmware), ("Network", network)]


class Installer(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.comatozze.Installer",
                         flags=Gio.ApplicationFlags.DEFAULT_FLAGS)
        self.payload = {}
        self.disks = []
        self.selected_path = None
        self.plan = None
        self.stack = None
        self.disk_list = None
        self.firmware = None
        self.status = None
        self.step_labels = []

    def do_activate(self):
        load_css()
        self.window = Gtk.ApplicationWindow(application=self, title="Comatozze OS Installer")
        self.window.set_default_size(1120, 760)
        self.window.set_size_request(900, 650)

        shell = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        shell.add_css_class("app-shell")
        shell.set_hexpand(True)
        shell.set_vexpand(True)

        sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        sidebar.set_size_request(250, -1)
        sidebar.add_css_class("sidebar")
        brand = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        mark = Gtk.Label(label="C")
        mark.add_css_class("brand-mark")
        brand_text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        name = Gtk.Label(label="COMATOZZE", xalign=0)
        name.add_css_class("brand-name")
        caption = Gtk.Label(label="OPERATING SYSTEM", xalign=0)
        caption.add_css_class("brand-caption")
        brand_text.append(name)
        brand_text.append(caption)
        brand.append(mark)
        brand.append(brand_text)
        sidebar.append(brand)

        divider = Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL)
        sidebar.append(divider)
        steps_heading = Gtk.Label(label="INSTALLATION", xalign=0)
        steps_heading.add_css_class("brand-caption")
        sidebar.append(steps_heading)
        for number, label in (("01", "Choose a drive"), ("02", "Review the plan"), ("03", "Install & verify")):
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            row.add_css_class("step")
            num = Gtk.Label(label=number)
            num.add_css_class("step-number")
            text = Gtk.Label(label=label, xalign=0)
            row.append(num)
            row.append(text)
            sidebar.append(row)
            self.step_labels.append(row)

        spacer = Gtk.Box()
        spacer.set_vexpand(True)
        sidebar.append(spacer)
        sidebar_warning = Gtk.Label(
            label="LIVE INSTALLER\n\nThe installer can erase only the disk you explicitly select and confirm.",
            xalign=0, wrap=True
        )
        sidebar_warning.add_css_class("warning-card")
        sidebar.append(sidebar_warning)
        version = Gtk.Label(label="COMATOZZE INSTALLER  •  UEFI", xalign=0)
        version.add_css_class("brand-caption")
        sidebar.append(version)
        shell.append(sidebar)

        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        content.set_hexpand(True)
        content.set_vexpand(True)
        content.set_margin_top(34)
        content.set_margin_bottom(28)
        content.set_margin_start(38)
        content.set_margin_end(38)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.stack.set_transition_duration(180)
        self.stack.set_vexpand(True)
        self.stack.add_named(self.build_drive_page(), "drive")
        self.stack.add_named(self.build_review_page(), "review")
        self.stack.add_named(self.build_complete_page(), "complete")
        content.append(self.stack)

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        footer.set_margin_top(18)
        self.status = Gtk.Label(label="Storage inspection is read-only.", xalign=0)
        self.status.add_css_class("muted")
        self.status.set_hexpand(True)
        footer.append(self.status)
        self.back_button = Gtk.Button(label="Back")
        self.back_button.set_visible(False)
        self.back_button.connect("clicked", self.go_back)
        footer.append(self.back_button)
        self.next_button = Gtk.Button(label="Review installation plan  →")
        self.next_button.add_css_class("suggested-action")
        self.next_button.connect("clicked", self.go_next)
        footer.append(self.next_button)
        content.append(footer)
        shell.append(content)

        self.window.set_child(shell)
        self.window.present()
        self.refresh_disks()

    def page_header(self, eyebrow, heading, description):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        label = Gtk.Label(label=eyebrow.upper(), xalign=0)
        label.add_css_class("brand-caption")
        title = Gtk.Label(label=heading, xalign=0)
        title.add_css_class("hero")
        title.set_wrap(True)
        subtitle = Gtk.Label(label=description, xalign=0, wrap=True)
        subtitle.add_css_class("subhero")
        box.append(label)
        box.append(title)
        box.append(subtitle)
        return box

    def build_drive_page(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=22)
        page.append(self.page_header(
            "Step 01 / Storage", "Where should Comatozze live?",
            "Choose a drive to inspect. Nothing will be erased, formatted, or changed."
        ))
        preflight = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        preflight.add_css_class("surface-card")
        preflight_title = Gtk.Label(label="Live system preflight", xalign=0)
        preflight_title.add_css_class("section-title")
        preflight.append(preflight_title)
        summary = "   •   ".join(f"{label}: {value}" for label, value in system_preflight())
        detail = Gtk.Label(label=summary, xalign=0, wrap=True)
        detail.add_css_class("muted")
        preflight.append(detail)
        page.append(preflight)
        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        card.add_css_class("surface-card")
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        heading = Gtk.Label(label="Available drives", xalign=0)
        heading.add_css_class("section-title")
        heading.set_hexpand(True)
        refresh = Gtk.Button(label="↻  Refresh")
        refresh.connect("clicked", lambda _b: self.refresh_disks())
        header.append(heading)
        header.append(refresh)
        card.append(header)
        self.disk_list = Gtk.ListBox()
        self.disk_list.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.disk_list.add_css_class("boxed-list")
        self.disk_list.connect("row-selected", self.on_disk_selected)
        scroll = Gtk.ScrolledWindow()
        scroll.set_min_content_height(220)
        scroll.set_max_content_height(330)
        scroll.set_child(self.disk_list)
        card.append(scroll)
        page.append(card)

        options = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        options.add_css_class("surface-card")
        option_title = Gtk.Label(label="Boot environment", xalign=0)
        option_title.add_css_class("section-title")
        option_desc = Gtk.Label(label="Choose the firmware mode used by the virtual machine or computer.", xalign=0, wrap=True)
        option_desc.add_css_class("muted")
        self.firmware = Gtk.DropDown.new_from_strings(["UEFI (required)"])
        options.append(option_title)
        options.append(option_desc)
        options.append(self.firmware)
        page.append(options)

        backup_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        backup_card.add_css_class("surface-card")
        backup_title = Gtk.Label(label="Back up CachyOS / Arch first", xalign=0)
        backup_title.add_css_class("section-title")
        backup_text = Gtk.Label(
            label="Open the graphical Backup & Migration Center to save your existing installation to a separate drive before replacing it. In the live USB, backup creation is intentionally disabled: create the backup from your existing desktop before rebooting into this installer.",
            xalign=0, wrap=True
        )
        backup_text.add_css_class("muted")
        backup_button = Gtk.Button(label="Open Backup & Migration Center  →")
        backup_button.connect("clicked", self.open_backup_center)
        backup_card.append(backup_title)
        backup_card.append(backup_text)
        backup_card.append(backup_button)
        page.append(backup_card)

        note = Gtk.Label(
            label="A drive marked unavailable is excluded from planning if it is mounted, removable, read-only, or below the minimum size. Eligibility is not a guarantee that a drive is safe to erase.",
            xalign=0, wrap=True
        )
        note.add_css_class("muted")
        page.append(note)
        return page

    def build_review_page(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        page.append(self.page_header(
            "Step 02 / Review", "Your installation blueprint",
            "Review the selected disk, partition layout, account settings and destructive confirmation before installation begins."
        ))
        self.review_target = Gtk.Label(label="No drive selected", xalign=0)
        self.review_target.add_css_class("section-title")
        target_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        target_card.add_css_class("surface-card")
        target_card.append(self.review_target)
        self.review_firmware = Gtk.Label(label="", xalign=0)
        self.review_firmware.add_css_class("muted")
        target_card.append(self.review_firmware)
        page.append(target_card)

        part_card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        part_card.add_css_class("surface-card")
        part_heading = Gtk.Label(label="Proposed partition layout", xalign=0)
        part_heading.add_css_class("section-title")
        part_card.append(part_heading)
        self.partition_rows = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        part_card.append(self.partition_rows)
        page.append(part_card)

        account = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        account.add_css_class("surface-card")
        account_title = Gtk.Label(label="Create your account", xalign=0)
        account_title.add_css_class("section-title")
        account_help = Gtk.Label(
            label="These settings are applied to the installed system. Use a strong password you have not used elsewhere.",
            xalign=0, wrap=True
        )
        account_help.add_css_class("muted")
        account.append(account_title)
        account.append(account_help)
        self.username_entry = Gtk.Entry()
        self.username_entry.set_text("user")
        self.hostname_entry = Gtk.Entry()
        self.hostname_entry.set_text("comatozze")
        self.timezone_entry = Gtk.Entry()
        self.timezone_entry.set_text("Australia/Melbourne")
        for caption, widget in (
            ("Username", self.username_entry),
            ("Computer name", self.hostname_entry),
            ("Timezone", self.timezone_entry),
        ):
            label = Gtk.Label(label=caption, xalign=0)
            label.add_css_class("muted")
            account.append(label)
            account.append(widget)
        self.password_entry = Gtk.PasswordEntry()
        self.password_entry.set_placeholder_text("New password (at least 10 characters)")
        self.password_confirm_entry = Gtk.PasswordEntry()
        self.password_confirm_entry.set_placeholder_text("Confirm new password")
        for caption, widget in (("Password", self.password_entry), ("Confirm password", self.password_confirm_entry)):
            label = Gtk.Label(label=caption, xalign=0)
            label.add_css_class("muted")
            account.append(label)
            account.append(widget)
        page.append(account)

        confirmation = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        confirmation.add_css_class("surface-card")
        confirmation_title = Gtk.Label(label="Confirm the reviewed target", xalign=0)
        confirmation_title.add_css_class("section-title")
        confirmation_help = Gtk.Label(
            label="First confirm the exact disk layout. A second confirmation below authorizes erasing only this selected disk.",
            xalign=0, wrap=True
        )
        confirmation_help.add_css_class("muted")
        self.review_phrase_label = Gtk.Label(label="", xalign=0, selectable=True)
        self.review_phrase_label.add_css_class("success-text")
        self.review_entry = Gtk.Entry()
        self.review_entry.set_placeholder_text("Type the review phrase shown above")
        self.erase_phrase_label = Gtk.Label(label="", xalign=0, selectable=True)
        self.erase_phrase_label.add_css_class("warning-card")
        self.erase_entry = Gtk.Entry()
        self.erase_entry.set_placeholder_text("Type the exact ERASE confirmation")
        confirmation.append(confirmation_title)
        confirmation.append(confirmation_help)
        confirmation.append(self.review_phrase_label)
        confirmation.append(self.review_entry)
        confirmation.append(self.erase_phrase_label)
        confirmation.append(self.erase_entry)
        page.append(confirmation)

        warning = Gtk.Label(
            label="DESTRUCTIVE INSTALL  •  Every partition and all data on the selected drive will be erased. Back up first. UEFI only; no dual-boot preservation or encryption in this build.",
            xalign=0, wrap=True
        )
        warning.add_css_class("warning-card")
        page.append(warning)
        # The account fields and two independent confirmations can exceed a
        # small laptop display; keep the footer controls fixed and scroll this page.
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.set_child(page)
        return scroll

    def build_complete_page(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=22)
        page.set_valign(Gtk.Align.CENTER)
        icon = Gtk.Label(label="✓")
        icon.add_css_class("brand-mark")
        icon.set_halign(Gtk.Align.START)
        page.append(icon)
        page.append(self.page_header(
            "Step 03 / Installation", "Installing Comatozze OS",
            "The installer is working on the selected drive. Keep the computer connected to power."
        ))
        self.complete_summary = Gtk.Label(label="", xalign=0, wrap=True)
        self.complete_summary.add_css_class("surface-card")
        page.append(self.complete_summary)
        self.install_log = Gtk.TextView()
        self.install_log.set_editable(False)
        self.install_log.set_monospace(True)
        self.install_log.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        log_scroll = Gtk.ScrolledWindow()
        log_scroll.set_vexpand(True)
        log_scroll.set_min_content_height(220)
        log_scroll.set_child(self.install_log)
        page.append(log_scroll)
        self.install_result = Gtk.Label(label="Waiting for installation.", xalign=0, wrap=True)
        self.install_result.add_css_class("warning-card")
        page.append(self.install_result)
        return page

    def open_backup_center(self, _button):
        executable = shutil.which("comatozze-backup")
        if not executable:
            self.status.set_text("Backup Center is not installed in this environment.")
            return
        try:
            subprocess.Popen([executable])
            self.status.set_text("Opened Backup & Migration Center.")
        except OSError as exc:
            self.status.set_text("Could not open Backup Center: " + str(exc))

    def refresh_disks(self):
        self.disk_list.remove_all()
        self.selected_path = None
        try:
            self.payload, self.disks = read_inventory()
        except PlanError as exc:
            self.status.set_text(str(exc))
            self.next_button.set_sensitive(False)
            return
        serial_counts = {}
        wwn_counts = {}
        for candidate in self.disks:
            serial = str(candidate.get("serial") or "").strip()
            wwn = str(candidate.get("wwn") or "").strip()
            if serial:
                serial_counts[serial] = serial_counts.get(serial, 0) + 1
            if wwn:
                wwn_counts[wwn] = wwn_counts.get(wwn, 0) + 1
        for disk in self.disks:
            row = Gtk.ListBoxRow()
            serial = str(disk.get("serial") or "").strip()
            wwn = str(disk.get("wwn") or "").strip()
            identity_kind = "serial" if serial and serial_counts.get(serial) == 1 else ("wwn" if wwn and wwn_counts.get(wwn) == 1 else "")
            identity_value = serial if identity_kind == "serial" else (wwn if identity_kind == "wwn" else "")
            install_eligible = bool(disk["eligible_for_dry_run"] and identity_value)
            row.set_selectable(install_eligible)
            row.set_activatable(install_eligible)
            box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            box.set_margin_top(12)
            box.set_margin_bottom(12)
            box.set_margin_start(14)
            box.set_margin_end(14)
            symbol = Gtk.Label(label="▣")
            symbol.add_css_class("success-text" if disk["eligible_for_dry_run"] else "muted")
            details = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
            name = Gtk.Label(label=f'{disk["path"]}  ·  {gib(disk["size_bytes"])}', xalign=0)
            name.add_css_class("disk-title")
            model = disk["model"] or "Unreported drive model"
            identity = (("S/N: " if identity_kind == "serial" else "WWN: ") + identity_value) if identity_value else "no unique stable disk identity — installation disabled"
            meta = Gtk.Label(label=f'{model}  ·  {disk["transport"]}  ·  {identity}', xalign=0)
            meta.add_css_class("disk-meta")
            details.append(name)
            details.append(meta)
            details.set_hexpand(True)
            badge = Gtk.Label(label="INSTALL READY" if install_eligible else "EXCLUDED")
            badge.add_css_class("pill" if install_eligible else "muted")
            box.append(symbol)
            box.append(details)
            box.append(badge)
            row.set_child(box)
            row._disk_path = disk["path"]
            row._eligible = install_eligible
            row._identity_kind = identity_kind
            row._identity_value = identity_value
            row._reason = "; ".join(disk["reasons"]) or "stable hardware identity unavailable"
            self.disk_list.append(row)
        eligible = sum(1 for disk in self.disks if disk["eligible_for_dry_run"] and ((str(disk.get("serial") or "").strip() and serial_counts.get(str(disk.get("serial") or "").strip()) == 1) or (str(disk.get("wwn") or "").strip() and wwn_counts.get(str(disk.get("wwn") or "").strip()) == 1)))
        self.status.set_text(f"{len(self.disks)} drive(s) detected  ·  {eligible} eligible for installation")
        self.next_button.set_sensitive(eligible > 0)

    def on_disk_selected(self, _list, row):
        self.selected_path = row._disk_path if row and row._eligible else None
        if row and row._eligible:
            self.disk_identity_kind = row._identity_kind
            self.disk_identity_value = row._identity_value
        if row and not row._eligible:
            self.status.set_text("This drive is excluded: " + row._reason)
        elif self.selected_path:
            self.status.set_text("Selected for installation review: " + self.selected_path)

    def go_next(self, _button):
        page = self.stack.get_visible_child_name()
        if page == "drive":
            if not self.selected_path:
                self.status.set_text("Select an eligible drive first.")
                return
            firmware = "uefi"
            try:
                self.plan = build_plan(self.payload, self.selected_path, firmware)
            except PlanError as exc:
                self.status.set_text("Could not build plan: " + str(exc))
                return
            self.populate_review()
            self.review_entry.set_text("")
            self.stack.set_visible_child_name("review")
            self.back_button.set_visible(True)
            self.next_button.set_label("Install Comatozze  →")
            self.step_labels[0].add_css_class("step-active")
            self.step_labels[1].add_css_class("step-active")
        elif page == "review":
            try:
                fresh_payload, _fresh_disks = read_inventory()
                verify_review(self.plan, fresh_payload, self.review_entry.get_text())
            except PlanError as exc:
                self.status.set_text("Review rejected: " + str(exc))
                return
            if self.password_entry.get_text() != self.password_confirm_entry.get_text():
                self.status.set_text("Passwords do not match.")
                return
            password = self.password_entry.get_text()
            if len(password) < 10:
                self.status.set_text("Password must be at least 10 characters.")
                return
            if self.erase_entry.get_text() != self.erase_phrase or not self.disk_identity_value:
                self.status.set_text("A matching hardware identity and exact ERASE phrase are required.")
                return
            config = {
                "target": self.selected_path, "identity_kind": self.disk_identity_kind, "identity_value": self.disk_identity_value,
                "confirmation": self.erase_phrase,
                "username": self.username_entry.get_text().strip(),
                "hostname": self.hostname_entry.get_text().strip(),
                "timezone": self.timezone_entry.get_text().strip(),
                "password": password,
            }
            self.password_entry.set_text("")
            self.password_confirm_entry.set_text("")
            self.payload = fresh_payload
            self.populate_complete()
            self.stack.set_visible_child_name("complete")
            self.next_button.set_visible(False)
            self.back_button.set_visible(False)
            self.status.set_text("Starting installation…")
            self.run_install(config)

    def run_install(self, config):
        # The live-image sudoers rule intentionally permits this exact per-UID
        # path. Create it exclusively: never truncate or follow a pre-existing
        # path in the shared /tmp directory.
        config_path = Path(f"/tmp/comatozze-installer-{os.getuid()}.json")
        try:
            fd = os.open(
                config_path,
                os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                0o600,
            )
            with os.fdopen(fd, "w") as handle:
                json.dump(config, handle)
                handle.flush()
                os.fsync(handle.fileno())
        except OSError as exc:
            self.install_result.set_text(
                "Could not safely prepare installer configuration: " + str(exc)
            )
            return
        # Do not retain the password in the GTK config object after staging.
        config["password"] = ""

        def worker():
            command = ["sudo", "-n", "/usr/bin/python3",
                       "/usr/local/lib/comatozze/installer_engine.py",
                       "--config", str(config_path)]
            try:
                process = subprocess.Popen(command, stdout=subprocess.PIPE,
                                           stderr=subprocess.STDOUT, text=True,
                                           bufsize=1)
                if process.stdout is not None:
                    for line in process.stdout:
                        GLib.idle_add(self.append_install_log, line.rstrip())
                code = process.wait()
                GLib.idle_add(self.finish_install, code)
            except OSError as exc:
                GLib.idle_add(self.finish_install, 127, str(exc))
            finally:
                # The engine removes the file when it starts, but sudo or
                # process startup can fail before the engine gets that chance.
                try:
                    config_path.unlink(missing_ok=True)
                except OSError as exc:
                    GLib.idle_add(
                        self.append_install_log,
                        "WARNING: could not remove temporary installer config: " + str(exc),
                    )
        threading.Thread(target=worker, daemon=True).start()

    def append_install_log(self, line):
        buffer = self.install_log.get_buffer()
        buffer.insert(buffer.get_end_iter(), line + "\n")
        return False

    def finish_install(self, code, error=None):
        if code == 0:
            self.install_result.set_text("Installer reported completion. Boot-test the installed system before using this on physical hardware.")
            self.status.set_text("Installation process completed.")
        else:
            self.install_result.set_text("Installation failed. Do not assume the target is bootable. " + (error or f"Exit code: {code}"))
            self.status.set_text("Installation failed; inspect the log.")
        return False

    def populate_review(self):
        target = self.plan["target"]
        self.review_target.set_text(f'{target["path"]}  ·  {gib(target["size_bytes"])}')
        self.review_firmware.set_text(f'{target["model"] or "Unknown model"}  ·  {self.plan["boot_mode"]}  ·  GPT')
        self.review_phrase_label.set_text(review_phrase(self.plan))
        disk = next((d for d in self.disks if d["path"] == self.selected_path), {})
        self.erase_phrase = f"ERASE {self.selected_path} {self.disk_identity_kind}:{self.disk_identity_value}"
        self.erase_phrase_label.set_text(self.erase_phrase)
        self.partition_rows.remove_all()
        for part in self.plan["partitions"]:
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            info = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
            label = Gtk.Label(label=f'Partition {part["number"]}  ·  {part["role"]}', xalign=0)
            label.add_css_class("disk-title")
            size = gib(part["size_bytes"])
            meta_text = f'{size}  ·  {part["filesystem"] or "BIOS metadata"}  ·  {part["mountpoint"] or "no mountpoint"}'
            if part.get("subvolumes"):
                meta_text += "  ·  " + ", ".join(part["subvolumes"])
            meta = Gtk.Label(label=meta_text, xalign=0, wrap=True)
            meta.add_css_class("disk-meta")
            info.append(label)
            info.append(meta)
            row.append(info)
            self.partition_rows.append(row)

    def populate_complete(self):
        self.complete_summary.set_text(
            f'Blueprint: {self.plan["schema"]}\n'
            f'Target: {self.plan["target"]["path"]}\n'
            f'Layout: {self.plan["partition_table"]} / {self.plan["boot_mode"]}\n'
            f'Partitions: {len(self.plan["partitions"])}\n'
            f'Mode: {self.plan["mode"]}\n'
            'The selected disk will be erased.'
        )

    def go_back(self, _button):
        page = self.stack.get_visible_child_name()
        if page == "complete":
            self.stack.set_visible_child_name("review")
            self.next_button.set_visible(True)
            self.next_button.set_label("Install Comatozze  →")
            self.back_button.set_label("Back")
        elif page == "review":
            self.stack.set_visible_child_name("drive")
            self.back_button.set_visible(False)
            self.next_button.set_label("Review installation plan  →")
            self.step_labels[1].remove_css_class("step-active")


if __name__ == "__main__":
    Installer().run([])
