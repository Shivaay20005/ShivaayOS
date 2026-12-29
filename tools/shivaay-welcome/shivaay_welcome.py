#!/usr/bin/env python3
"""ShivaayOS Welcome — first-boot setup app.

GTK 4 + libadwaita (PyGObject) desktop app that gives new users a single
window to:
  * choose a profile (Everyday / CS Web / Systems C++ / Data & AI)
  * install curated Flatpak apps (VS Code, Obsidian, Discord, ...)
  * install CS dev tracks through `shivaay setup-dev <track> --apply`
  * run the Dev Doctor and read offline cheatsheets
  * toggle "Show on startup" (stored in ~/.config/shivaayos/welcome.json)

Graceful fallback: exits cleanly with a helpful message when no display
or no GTK 4 / libadwaita bindings are available.

CLI:
  shivaay-welcome              launch the app (from the app menu)
  shivaay-welcome --autostart  launch only if "Show on startup" is enabled
  shivaay-welcome --doctor     print `shivaay doctor` output to stdout and exit
"""

from __future__ import annotations

import argparse
import json
import os
import shlex
import shutil
import subprocess
import sys
import webbrowser
from pathlib import Path

APP_ID = "org.shivaayos.Welcome"
VERSION = "1.0.0"
REPO_URL = "https://github.com/Shivaay20005/ShivaayOS"
CONFIG_PATH = Path.home() / ".config" / "shivaayos" / "welcome.json"
FLATHUB_REPO = "https://dl.flathub.org/repo/flathub.flatpakrepo"

FLATPAK_APPS = [
    ("com.visualstudio.code", "Visual Studio Code", "Code editor with extensions support"),
    ("md.obsidian.Obsidian", "Obsidian", "Markdown notes and knowledge base"),
    ("com.discordapp.Discord", "Discord", "Voice, video and text chat"),
    ("com.spotify.Client", "Spotify", "Music streaming"),
    ("com.github.tchx84.Flatseal", "Flatseal", "Manage Flatpak app permissions"),
    ("io.missioncenter.MissionCenter", "Mission Center", "System resource monitor"),
]

FLATPAK_EVERYDAY = ["com.spotify.Client", "io.missioncenter.MissionCenter", "com.github.tchx84.Flatseal"]

DEV_TRACKS = [
    ("web", "CS Web Track", "Node.js, npm, Git and build tools for web development"),
    ("cpp", "Systems C++ Track", "GCC, G++, GDB, CMake, Clang and Valgrind"),
    ("python", "Python Track", "Python 3, pip, venv and development headers"),
    ("java", "Java Track", "OpenJDK (default-jdk) for Java and DSA practice"),
    ("all", "Full CS Core", "Everything above in one go"),
]

CHEATSHEET_TOPICS = ["git", "linux", "docker", "gcc", "python", "sql"]

SHORTCUTS_TEXT = """\
GNOME desktop shortcuts
=======================
  Super                     Activities overview
  Super + type              Search apps, files, settings
  Ctrl + Alt + T            Open terminal
  Super + Arrow keys        Snap windows left / right / maximise
  Alt + Tab                 Switch between windows
  Super + H                 Minimise or unmaximise window
  Super + L                 Lock screen
  Super + D                 Show desktop
  Print                     Screenshot (whole screen)
  Shift + Print             Screenshot (selected area)
  Super + V                 Notification list

Terminal shortcuts
==================
  Ctrl + Shift + C / V      Copy / paste
  Ctrl + R                  Reverse-search shell history
  Ctrl + A / Ctrl + E       Jump to start / end of the line
  Ctrl + U / Ctrl + K       Cut before / after the cursor
  Ctrl + W                  Delete previous word
  Ctrl + L                  Clear the terminal
  Ctrl + C                  Cancel the running command
  Ctrl + D                  End input / close the shell
  Tab                       Auto-complete paths and commands

ShivaayOS commands
==================
  shivaay fetch                        ASCII emblem + system info card
  shivaay doctor                       Check your CS toolchain
  shivaay study start 25 --block       Pomodoro + distraction blocking
  sudo shivaay study unblock           Restore /etc/hosts
  shivaay setup-dev web --apply        Install a CS track
  shivaay cheatsheet git               Offline cheatsheets
  shivaay study domains                List default blocked domains
"""


# --------------------------------------------------------------------------
# Config (Show on startup)
# --------------------------------------------------------------------------
def load_config() -> dict:
    default = {"show_on_startup": True, "version": 1}
    try:
        raw = CONFIG_PATH.read_text(encoding="utf-8")
        data = json.loads(raw)
        if isinstance(data, dict):
            default.update(data)
    except (OSError, ValueError):
        pass
    return default


def save_config(config: dict) -> None:
    try:
        CONFIG_PATH.parent.mkdir(parents=True, exist_ok=True)
        CONFIG_PATH.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
    except OSError as exc:
        print(f"shivaay-welcome: could not save {CONFIG_PATH}: {exc}", file=sys.stderr)


# --------------------------------------------------------------------------
# Shivaay CLI discovery & helpers
# --------------------------------------------------------------------------
def find_shivaay() -> list[str] | None:
    found = shutil.which("shivaay")
    if found:
        return [found]
    repo_copy = Path(__file__).resolve().parent.parent / "shivaay-cli" / "shivaay"
    if repo_copy.is_file():
        return [sys.executable, str(repo_copy)]
    return None


def capture_shivaay(args: list[str], timeout: int = 120) -> str:
    base = find_shivaay()
    if base is None:
        return (
            "The `shivaay` command was not found on this system.\n\n"
            "Install it with:\n  sudo install -Dm755 tools/shivaay-cli/shivaay /usr/local/bin/shivaay\n"
        )
    env = dict(os.environ)
    env["NO_COLOR"] = "1"
    env.pop("SHIVAAY_COLOR", None)
    try:
        proc = subprocess.run(
            [*base, *args],
            capture_output=True,
            text=True,
            timeout=timeout,
            env=env,
            check=False,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        return f"Could not run shivaay: {exc}\n"
    output = (proc.stdout or "") + (proc.stderr or "")
    if proc.returncode != 0 and f"exit code" not in output:
        output += f"\n[shivaay exited with code {proc.returncode}]\n"
    return output.strip() or "(no output)"


# --------------------------------------------------------------------------
# Headless commands
# --------------------------------------------------------------------------
def headless_doctor() -> int:
    base = find_shivaay()
    if base is None:
        print("shivaay CLI not found; install it to /usr/local/bin/shivaay first.", file=sys.stderr)
        return 1
    return subprocess.call([*base, "doctor"])


# --------------------------------------------------------------------------
# GUI (imported lazily so headless machines never touch GTK)
# --------------------------------------------------------------------------
def run_gui(argv: list[str], show_from_autostart: bool) -> int:
    if not (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")):
        print("ShivaayOS Welcome needs a graphical desktop session (no DISPLAY or WAYLAND_DISPLAY set).")
        print("Headless options:")
        print("  shivaay-welcome --doctor     print the Dev Doctor report")
        print("  shivaay doctor               same, from the CLI")
        print("  shivaay cheatsheet git       offline cheatsheets")
        return 0

    try:
        import gi

        gi.require_version("Gtk", "4.0")
        gi.require_version("Adw", "1")
        from gi.repository import Adw, Gio, GLib, Gtk  # noqa: F401
    except Exception as exc:  # ImportError, ValueError (missing typelib), etc.
        print("ShivaayOS Welcome requires GTK 4 and libadwaita Python bindings, which are not available:")
        print(f"  {exc}")
        print("Install them with:")
        print("  sudo apt install python3-gi gir1.2-gtk-4.0 gir1.2-adw-1")
        print("Meanwhile you can use: shivaay doctor | shivaay setup-dev web --apply | shivaay cheatsheet git")
        return 0

    class WelcomeWindow(Adw.ApplicationWindow):
        def __init__(self, app: Adw.Application, config: dict) -> None:
            super().__init__(application=app, title="ShivaayOS Welcome")
            self.config = config
            self.set_default_size(760, 820)
            self.set_size_request(480, 480)
            self.flatpak_checks: dict[str, object] = {}

            toolbar = Adw.ToolbarView()
            header = Adw.HeaderBar()
            header.set_title_widget(
                Adw.WindowTitle(
                    title="ShivaayOS Welcome",
                    subtitle="Zero-Setup Linux for CS Students & Everyday Users",
                )
            )
            toolbar.add_top_bar(header)

            page = Adw.PreferencesPage()
            toolbar.set_content(page)

            self.toast_overlay = Adw.ToastOverlay()
            self.toast_overlay.set_child(toolbar)
            self.set_content(self.toast_overlay)

            page.add(self._build_welcome_group())
            page.add(self._build_startup_group())
            page.add(self._build_profiles_group())
            page.add(self._build_tracks_group())
            page.add(self._build_flatpak_group())
            page.add(self._build_tools_group())
            page.add(self._build_cheatsheet_group())
            page.add(self._build_about_group())

        # ---------------- UI builders ----------------
        def _build_welcome_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("Welcome")
            label = Gtk.Label()
            label.set_markup(
                "<b>ShivaayOS 1.0</b> is ready to use.\n"
                "Pick a profile below, install optional apps and dev tracks, or jump straight "
                "into the terminal with <tt>shivaay fetch</tt> and <tt>shivaay doctor</tt>."
            )
            label.set_wrap(True)
            label.set_xalign(0.0)
            label.set_margin_top(8)
            label.set_margin_bottom(8)
            label.set_margin_start(4)
            label.set_margin_end(4)
            row = Adw.PreferencesRow()
            row.set_child(label)
            group.add(row)
            return group

        def _build_startup_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("Startup")
            switch = Adw.SwitchRow()
            switch.set_title("Show on startup")
            switch.set_subtitle("Open ShivaayOS Welcome automatically after login")
            switch.set_active(bool(self.config.get("show_on_startup", True)))
            switch.connect("notify::active", self._on_startup_toggled)
            group.add(switch)
            return group

        def _build_profiles_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("Quick profiles")
            group.set_description("One-click setups for common student and everyday workflows")
            profiles = [
                ("Everyday", "Spotify, Mission Center and Flatseal via Flatpak", "everyday"),
                ("CS Web", "Web dev track + VS Code", "web"),
                ("Systems C++", "C/C++ toolchain + VS Code", "cpp"),
                ("Data & AI", "Python track + VS Code + Obsidian", "data"),
            ]
            for title, subtitle, key in profiles:
                row = Adw.ActionRow(title=title, subtitle=subtitle)
                button = Gtk.Button(label="Set up")
                button.set_valign(Gtk.Align.CENTER)
                button.add_css_class("pill")
                button.connect("clicked", lambda _b, k=key: self._apply_profile(k))
                row.add_suffix(button)
                row.set_activatable_widget(button)
                group.add(row)
            return group

        def _build_tracks_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("CS developer tracks")
            group.set_description("Installs APT packages with sudo inside a terminal window")
            for track, title, subtitle in DEV_TRACKS:
                row = Adw.ActionRow(title=title, subtitle=subtitle)
                button = Gtk.Button(label="Install")
                button.set_valign(Gtk.Align.CENTER)
                button.add_css_class("pill")
                button.connect("clicked", lambda _b, t=track: self._install_track(t))
                row.add_suffix(button)
                row.set_activatable_widget(button)
                group.add(row)
            return group

        def _build_flatpak_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("Flatpak apps")
            group.set_description("Installed per-user from Flathub; no sudo password required")
            for app_id, name, description in FLATPAK_APPS:
                row = Adw.ActionRow(title=name, subtitle=app_id)
                row.set_tooltip_text(description)
                check = Gtk.CheckButton()
                check.set_valign(Gtk.Align.CENTER)
                check.set_active(app_id == "com.visualstudio.code")
                self.flatpak_checks[app_id] = check
                row.add_prefix(check)
                row.set_activatable_widget(check)
                group.add(row)
            action_row = Adw.ActionRow(
                title="Install selected apps",
                subtitle="Adds the Flathub remote (if needed) and installs the checked apps",
            )
            install_button = Gtk.Button(label="Install")
            install_button.set_valign(Gtk.Align.CENTER)
            install_button.add_css_class("suggested-action")
            install_button.connect("clicked", self._install_selected_flatpaks)
            action_row.add_suffix(install_button)
            action_row.set_activatable_widget(install_button)
            group.add(action_row)
            return group

        def _build_tools_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("Dev Doctor")
            group.set_description("Verify that your compilers, runtimes and tools are ready")
            row = Adw.ActionRow(title="Run Dev Doctor", subtitle="Shows the status of git, gcc, g++, python3, node, docker and more")
            button = Gtk.Button(label="Run")
            button.set_valign(Gtk.Align.CENTER)
            button.add_css_class("suggested-action")
            button.connect("clicked", self._on_doctor_clicked)
            row.add_suffix(button)
            row.set_activatable_widget(button)
            group.add(row)
            return group

        def _build_cheatsheet_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("Offline cheatsheets")
            group.set_description("Quick references that work without internet")
            box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            box.set_margin_top(10)
            box.set_margin_bottom(10)
            box.set_margin_start(10)
            box.set_margin_end(10)
            box.set_halign(Gtk.Align.FILL)
            for topic in CHEATSHEET_TOPICS:
                button = Gtk.Button(label=topic)
                button.set_hexpand(True)
                button.connect("clicked", lambda _b, t=topic: self._show_cheatsheet(t))
                box.append(button)
            row = Adw.PreferencesRow()
            row.set_child(box)
            group.add(row)
            return group

        def _build_about_group(self):
            group = Adw.PreferencesGroup()
            group.set_title("Learn more")
            shortcuts = Adw.ActionRow(title="Keyboard shortcuts", subtitle="GNOME and terminal shortcut reference")
            shortcuts_button = Gtk.Button(label="View")
            shortcuts_button.set_valign(Gtk.Align.CENTER)
            shortcuts_button.add_css_class("pill")
            shortcuts_button.connect("clicked", lambda _b: self._show_text("Keyboard shortcuts", SHORTCUTS_TEXT))
            shortcuts.add_suffix(shortcuts_button)
            shortcuts.set_activatable_widget(shortcuts_button)
            group.add(shortcuts)

            repo = Adw.ActionRow(title="Project repository", subtitle=REPO_URL)
            repo_button = Gtk.Button(label="Open")
            repo_button.set_valign(Gtk.Align.CENTER)
            repo_button.add_css_class("pill")
            repo_button.connect("clicked", self._on_repo_clicked)
            repo.add_suffix(repo_button)
            repo.set_activatable_widget(repo_button)
            group.add(repo)

            about = Adw.ActionRow(
                title="About ShivaayOS",
                subtitle="Independent community remix based on Ubuntu 24.04 LTS. Not affiliated with Canonical Ltd.",
            )
            group.add(about)
            return group

        # ---------------- Actions ----------------
        def _toast(self, message: str) -> None:
            self.toast_overlay.add_toast(Adw.Toast(title=message, timeout=3))

        def _on_startup_toggled(self, switch, _pspec) -> None:
            self.config["show_on_startup"] = bool(switch.get_active())
            save_config(self.config)
            state = "enabled" if self.config["show_on_startup"] else "disabled"
            self._toast(f"Show on startup {state}")

        def _shell_command(self, command: str) -> str:
            return (
                f"{command}; rc=$?; echo; "
                f"echo \"[ShivaayOS] finished with exit code $rc\"; "
                f"read -r -p 'Press Enter to close this window...' _"
            )

        def _spawn_terminal(self, title: str, command: str) -> bool:
            wrapped = self._shell_command(command)
            candidates = [
                ["gnome-terminal", "--title", title, "--", "bash", "-lc", wrapped],
                ["kgx", "--title", title, "--", "bash", "-lc", wrapped],
                ["ptyxis", "--new-window", "--title", title, "--", "bash", "-lc", wrapped],
                ["xfce4-terminal", "--title", title, "-x", "bash", "-lc", wrapped],
                ["konsole", "-e", "bash", "-lc", wrapped],
                ["xterm", "-T", title, "-e", "bash", "-lc", wrapped],
            ]
            for cmd in candidates:
                if shutil.which(cmd[0]) is None:
                    continue
                try:
                    subprocess.Popen(cmd, start_new_session=True)
                    return True
                except OSError:
                    continue
            return False

        def _run_or_explain(self, title: str, command: str) -> None:
            if self._spawn_terminal(title, command):
                self._toast("Opened a terminal to run the command")
                return
            message = (
                "No terminal emulator was found (tried gnome-terminal, kgx, ptyxis, xfce4-terminal, "
                "konsole, xterm).\n\nRun this command manually:\n\n"
                f"{command}"
            )
            dialog = Adw.MessageDialog(transient_for=self, heading=title, body=message)
            dialog.add_response("close", "Close")
            dialog.set_default_response("close")
            dialog.set_close_response("close")
            dialog.connect("response", lambda d, _r: d.close())
            dialog.present()

        def _show_text(self, title: str, text: str) -> None:
            win = Gtk.Window(title=title, transient_for=self, modal=True)
            win.set_default_size(780, 580)
            header = Adw.HeaderBar()
            scrolled = Gtk.ScrolledWindow()
            scrolled.set_vexpand(True)
            scrolled.set_hexpand(True)
            view = Gtk.TextView()
            view.set_editable(False)
            view.set_cursor_visible(False)
            view.set_monospace(True)
            view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
            view.set_left_margin(14)
            view.set_right_margin(14)
            view.set_top_margin(12)
            view.set_bottom_margin(12)
            view.get_buffer().set_text(text)
            scrolled.set_child(view)
            toolbar = Adw.ToolbarView()
            toolbar.add_top_bar(header)
            toolbar.set_content(scrolled)
            win.set_content(toolbar)
            win.present()

        def _shivaay_text(self, title: str, args: list[str]) -> None:
            self._show_text(title, capture_shivaay(args))

        def _on_doctor_clicked(self, _button) -> None:
            self._shivaay_text("ShivaayOS Dev Doctor", ["doctor"])

        def _show_cheatsheet(self, topic: str) -> None:
            self._shivaay_text(f"Cheatsheet: {topic}", ["cheatsheet", topic])

        def _on_repo_clicked(self, _button) -> None:
            try:
                webbrowser.open(REPO_URL)
            except Exception:
                self._toast(f"Open {REPO_URL} in your browser")

        def _flatpak_setup_command(self, app_ids: list[str]) -> str:
            packages = " ".join(shlex.quote(a) for a in app_ids)
            return (
                f"flatpak remote-add --if-not-exists --user flathub {shlex.quote(FLATHUB_REPO)} && "
                f"flatpak install -y --user flathub {packages}"
            )

        def _install_selected_flatpaks(self, _button) -> None:
            selected = [app_id for app_id, check in self.flatpak_checks.items() if check.get_active()]
            if not selected:
                self._toast("Tick at least one app first")
                return
            self._run_or_explain("Install Flatpak apps", self._flatpak_setup_command(selected))

        def _install_track(self, track: str) -> None:
            base = find_shivaay()
            if base is None:
                # Fall back to plain package names when the CLI is not installed yet.
                packages = {
                    "web": "nodejs npm git curl build-essential",
                    "cpp": "build-essential gcc g++ gdb cmake make clang valgrind",
                    "python": "python3 python3-pip python3-venv python3-dev",
                    "java": "default-jdk",
                    "all": "nodejs npm git curl build-essential gcc g++ gdb cmake make clang valgrind python3 python3-pip python3-venv python3-dev default-jdk",
                }.get(track, "")
                command = f"sudo apt-get update && sudo apt-get install -y {packages}".strip()
            else:
                command = " ".join(shlex.quote(part) for part in [*base, "setup-dev", track, "--apply"])
            self._run_or_explain(f"Install {track} track", command)

        def _apply_profile(self, profile: str) -> None:
            if profile == "everyday":
                self._run_or_explain("Everyday profile", self._flatpak_setup_command(FLATPAK_EVERYDAY))
                return
            if profile == "web":
                self._run_or_explain("CS Web profile", self._profile_command("web", ["com.visualstudio.code"]))
                return
            if profile == "cpp":
                self._run_or_explain("Systems C++ profile", self._profile_command("cpp", ["com.visualstudio.code"]))
                return
            if profile == "data":
                self._run_or_explain(
                    "Data & AI profile",
                    self._profile_command(
                        "python", ["com.visualstudio.code", "md.obsidian.Obsidian"]
                    ),
                )
                return
            self._toast(f"Unknown profile: {profile}")

        def _profile_command(self, track: str, app_ids: list[str]) -> str:
            base = find_shivaay()
            if base is None:
                # Fall back to plain package names when the CLI is not installed yet.
                packages = {
                    "web": "nodejs npm git curl build-essential",
                    "cpp": "build-essential gcc g++ gdb cmake make clang valgrind",
                    "python": "python3 python3-pip python3-venv python3-dev",
                    "java": "default-jdk",
                }.get(track, "")
                track_cmd = f"sudo apt-get update && sudo apt-get install -y {packages}".strip()
            else:
                track_cmd = " ".join(shlex.quote(part) for part in [*base, "setup-dev", track, "--apply"])
            return f"{track_cmd} && {self._flatpak_setup_command(app_ids)}"

    class WelcomeApp(Adw.Application):
        def __init__(self, config: dict) -> None:
            super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.DEFAULT_FLAGS)
            self.config = config
            self.window = None

        def do_activate(self) -> None:
            if self.window is None:
                self.window = WelcomeWindow(self, self.config)
            self.window.present()

    config = load_config()
    if show_from_autostart and not config.get("show_on_startup", True):
        return 0
    app = WelcomeApp(config)
    return int(app.run([argv[0]]))


# --------------------------------------------------------------------------
# Entry point
# --------------------------------------------------------------------------
def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="shivaay-welcome",
        description="ShivaayOS Welcome — first-boot setup app (GTK 4 + libadwaita).",
    )
    parser.add_argument("--autostart", action="store_true", help="only launch when 'Show on startup' is enabled")
    parser.add_argument("--doctor", action="store_true", help="print `shivaay doctor` output to stdout and exit")
    parser.add_argument("--version", action="version", version=f"shivaay-welcome {VERSION} (ShivaayOS)")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.doctor:
        return headless_doctor()
    return run_gui(sys.argv if argv is None else [sys.argv[0], *argv], show_from_autostart=args.autostart)


if __name__ == "__main__":
    sys.exit(main())
