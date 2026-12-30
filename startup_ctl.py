#!/usr/bin/env python3
"""User session autostart (.desktop) and systemd --user service helper for Serpantinum Startup Manager.

Operates strictly on the current user's XDG autostart directory (~/.config/autostart)
and systemd --user session. Never modifies system files under /etc and never requires root.
"""

import argparse
import json
import locale
import os
import re
import shutil
import subprocess
import sys

XDG_CONFIG_HOME = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
USER_AUTOSTART = os.path.join(os.path.expanduser(XDG_CONFIG_HOME), "autostart")
SYSTEM_AUTOSTART_DIRS = [
    d for d in (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if d
]


def _build_app_dirs():
    raw = []
    data_home = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    raw.append(os.path.join(os.path.expanduser(data_home), "applications"))
    data_dirs = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    for d in data_dirs.split(":"):
        d = d.strip()
        if d:
            raw.append(os.path.join(os.path.expanduser(d), "applications"))
    raw.extend([
        "/usr/local/share/applications",
        "/usr/share/applications",
        os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
        "/var/lib/flatpak/exports/share/applications",
    ])
    seen = set()
    out = []
    for p in raw:
        norm = os.path.abspath(os.path.normpath(p))
        if norm not in seen:
            seen.add(norm)
            out.append(norm)
    return out


APP_DIRS = _build_app_dirs()

DESKTOP_ID_RE = re.compile(r"^[A-Za-z0-9._@+-]+\.desktop$")
UNIT_RE = re.compile(r"^[A-Za-z0-9._@:\\-]+\.service$")
ALLOWED_ACTIONS = {"start", "stop", "restart", "enable", "disable"}


def out_json(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def get_lang_codes():
    lang = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    if not lang:
        try:
            lang = locale.getlocale()[0] or ""
        except Exception:
            lang = ""
    lang = lang.split(".")[0].split("@")[0]
    codes = []
    if lang:
        codes.append(lang)
        if "_" in lang:
            codes.append(lang.split("_")[0])
    return codes


def parse_desktop_file(path):
    """Parse the [Desktop Entry] section of a .desktop file without interpolating values."""
    entry = {}
    in_section = False
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for raw in f:
                line = raw.strip()
                if not line or line.startswith("#"):
                    continue
                if line.startswith("[") and line.endswith("]"):
                    in_section = (line == "[Desktop Entry]")
                    continue
                if not in_section or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                k = k.strip()
                if k not in entry:
                    entry[k] = v.strip()
    except OSError:
        return None
    return entry


def localized_val(entry, key, langs):
    for code in langs:
        lk = f"{key}[{code}]"
        if entry.get(lk):
            return entry[lk]
    return entry.get(key, "")


def clean_exec_display(raw_exec):
    if not raw_exec:
        return ""
    return re.sub(r"\s+%[fFuUdDnNickvm]\b", "", raw_exec).strip()


def is_autostart_enabled(entry):
    if str(entry.get("Hidden", "")).lower() == "true":
        return False
    if str(entry.get("X-GNOME-Autostart-enabled", "")).lower() == "false":
        return False
    return True


def collect_autostart(langs):
    sys_map = {}
    for base in SYSTEM_AUTOSTART_DIRS:
        ad = os.path.join(base, "autostart")
        if not os.path.isdir(ad):
            continue
        for fname in sorted(os.listdir(ad)):
            if not fname.endswith(".desktop") or not DESKTOP_ID_RE.match(fname):
                continue
            if fname not in sys_map:
                p = os.path.join(ad, fname)
                if os.path.isfile(p):
                    sys_map[fname] = p

    user_map = {}
    if os.path.isdir(USER_AUTOSTART):
        for fname in sorted(os.listdir(USER_AUTOSTART)):
            if not fname.endswith(".desktop") or not DESKTOP_ID_RE.match(fname):
                continue
            p = os.path.join(USER_AUTOSTART, fname)
            if os.path.isfile(p):
                user_map[fname] = p

    all_ids = sorted(set(sys_map.keys()) | set(user_map.keys()))
    items = []
    for fid in all_ids:
        in_sys = fid in sys_map
        in_user = fid in user_map
        sys_entry = parse_desktop_file(sys_map[fid]) if in_sys else {}
        user_entry = parse_desktop_file(user_map[fid]) if in_user else {}
        if sys_entry is None:
            sys_entry = {}
        if user_entry is None:
            user_entry = {}

        merged = dict(sys_entry)
        merged.update(user_entry)

        name = localized_val(merged, "Name", langs) or fid[:-8]
        comment = localized_val(merged, "Comment", langs) or localized_val(merged, "GenericName", langs)
        exec_cmd = clean_exec_display(merged.get("Exec", ""))
        enabled = is_autostart_enabled(merged)

        items.append({
            "id": fid,
            "name": name,
            "comment": comment,
            "exec": exec_cmd,
            "enabled": enabled,
            "source": "system" if in_sys else "user",
            "overridden": bool(in_sys and in_user),
        })

    items.sort(key=lambda x: (0 if x["source"] == "user" else 1, 0 if x["enabled"] else 1, x["name"].lower()))
    return items


def collect_systemd_services():
    systemctl = shutil.which("systemctl")
    if not systemctl:
        return [], False

    unit_files = {}
    try:
        r1 = subprocess.run(
            [systemctl, "--user", "list-unit-files", "--type=service", "--no-pager", "--no-legend"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=6
        )
        if r1.returncode != 0:
            return [], False
        for line in r1.stdout.splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[0].endswith(".service"):
                unit_files[parts[0]] = parts[1]
    except Exception:
        return [], False

    runtime = {}
    try:
        r2 = subprocess.run(
            [systemctl, "--user", "list-units", "--type=service", "--all", "--no-pager", "--no-legend", "--output=json"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=6
        )
        if r2.returncode != 0:
            return [], False
        if r2.stdout.strip():
            data = json.loads(r2.stdout)
            if isinstance(data, list):
                for row in data:
                    u = row.get("unit", "")
                    if u.endswith(".service"):
                        runtime[u] = row
    except Exception:
        return [], False

    all_units = set(unit_files.keys()) | set(runtime.keys())
    services = []
    for u in all_units:
        # Filter out noisy D-Bus transient activation services, uninstantiated templates, and XDG autostart generated wrappers
        if u.startswith("dbus-:1.") or "@.service" in u or u.endswith("@autostart.service"):
            continue
        uf_state = unit_files.get(u, "")
        if uf_state == "alias":
            continue
        rt = runtime.get(u, {})
        active_state = rt.get("active", "inactive")
        sub_state = rt.get("sub", "dead")
        desc = rt.get("description", "")
        if not desc or desc == u:
            desc = ""
        short_name = u[:-8] if u.endswith(".service") else u
        can_toggle_enable = uf_state in ("enabled", "disabled")
        services.append({
            "unit": u,
            "name": short_name,
            "description": desc,
            "activeState": active_state,
            "subState": sub_state,
            "unitFileState": uf_state or "transient",
            "canToggleEnable": can_toggle_enable,
            "isEnabled": uf_state == "enabled",
            "isActive": active_state == "active",
            "isFailed": active_state == "failed",
        })

    def sort_key(s):
        prio = 3
        if s["isFailed"]:
            prio = 0
        elif s["isActive"]:
            prio = 1
        elif s["isEnabled"]:
            prio = 2
        return (prio, s["name"].lower())

    services.sort(key=sort_key)
    return services, True


def cmd_list():
    langs = get_lang_codes()
    autostart = collect_autostart(langs)
    services, has_systemd = collect_systemd_services()
    out_json({
        "ok": True,
        "autostart": autostart,
        "services": services,
        "hasSystemd": has_systemd,
        "hasJournalctl": shutil.which("journalctl") is not None,
        "counts": {
            "autostartEnabled": sum(1 for a in autostart if a["enabled"]),
            "autostartTotal": len(autostart),
            "servicesRunning": sum(1 for s in services if s["isActive"]),
            "servicesFailed": sum(1 for s in services if s["isFailed"]),
            "servicesEnabled": sum(1 for s in services if s["isEnabled"]),
            "servicesTotal": len(services),
        },
    })
    return 0


def cmd_list_apps():
    langs = get_lang_codes()
    existing_enabled = {a["id"] for a in collect_autostart(langs) if a["enabled"]}
    seen_ids = set()
    apps = []
    for d in APP_DIRS:
        if not os.path.isdir(d):
            continue
        for fname in sorted(os.listdir(d)):
            if not fname.endswith(".desktop") or not DESKTOP_ID_RE.match(fname):
                continue
            if fname in seen_ids or fname in existing_enabled:
                continue
            p = os.path.join(d, fname)
            if not os.path.isfile(p):
                continue
            entry = parse_desktop_file(p)
            if not entry:
                continue
            if entry.get("Type", "Application") != "Application":
                continue
            if str(entry.get("NoDisplay", "")).lower() == "true":
                continue
            if str(entry.get("Hidden", "")).lower() == "true":
                continue
            name = localized_val(entry, "Name", langs)
            exec_cmd = clean_exec_display(entry.get("Exec", ""))
            if not name or not exec_cmd:
                continue
            seen_ids.add(fname)
            apps.append({
                "id": fname,
                "name": name,
                "comment": localized_val(entry, "Comment", langs) or localized_val(entry, "GenericName", langs),
                "exec": exec_cmd,
                "path": p,
            })
    apps.sort(key=lambda x: x["name"].lower())
    out_json({"ok": True, "apps": apps})
    return 0


def _update_desktop_flags(src_path, dst_path, enabled):
    lines = []
    if os.path.isfile(src_path):
        with open(src_path, "r", encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
    else:
        lines = ["[Desktop Entry]", "Type=Application"]

    out_lines = []
    in_entry = False
    found_entry = False
    wrote_hidden = False
    wrote_gnome = False

    hidden_val = "false" if enabled else "true"
    gnome_val = "true" if enabled else "false"

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_entry:
                if not wrote_hidden:
                    out_lines.append(f"Hidden={hidden_val}")
                    wrote_hidden = True
                if not wrote_gnome:
                    out_lines.append(f"X-GNOME-Autostart-enabled={gnome_val}")
                    wrote_gnome = True
            in_entry = (stripped == "[Desktop Entry]")
            if in_entry:
                found_entry = True
            out_lines.append(line)
            continue

        if in_entry and "=" in stripped:
            k = stripped.split("=", 1)[0].strip()
            if k == "Hidden":
                out_lines.append(f"Hidden={hidden_val}")
                wrote_hidden = True
                continue
            if k == "X-GNOME-Autostart-enabled":
                out_lines.append(f"X-GNOME-Autostart-enabled={gnome_val}")
                wrote_gnome = True
                continue

        out_lines.append(line)

    if not found_entry:
        out_lines.insert(0, "[Desktop Entry]")
    if not wrote_hidden:
        out_lines.append(f"Hidden={hidden_val}")
    if not wrote_gnome:
        out_lines.append(f"X-GNOME-Autostart-enabled={gnome_val}")

    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    with open(dst_path, "w", encoding="utf-8") as f:
        f.write("\n".join(out_lines) + "\n")


def _find_system_autostart(fid):
    for base in SYSTEM_AUTOSTART_DIRS:
        p = os.path.join(base, "autostart", fid)
        if os.path.isfile(p):
            return p
    return ""


def cmd_toggle_autostart(fid, enable):
    if not DESKTOP_ID_RE.match(fid):
        out_json({"ok": False, "error": "Invalid desktop entry id."})
        return 1
    user_path = os.path.join(USER_AUTOSTART, fid)
    sys_path = _find_system_autostart(fid)
    if not os.path.isfile(user_path) and not sys_path:
        out_json({"ok": False, "error": "Autostart entry not found."})
        return 1
    try:
        src = user_path if os.path.isfile(user_path) else sys_path
        _update_desktop_flags(src, user_path, enable)
    except OSError as e:
        out_json({"ok": False, "error": str(e)})
        return 1
    out_json({"ok": True, "id": fid, "enabled": enable})
    return 0


def cmd_add_autostart(from_desktop, name, exec_cmd, comment):
    os.makedirs(USER_AUTOSTART, exist_ok=True)
    if from_desktop:
        norm = os.path.abspath(os.path.normpath(from_desktop))
        allowed_roots = [os.path.abspath(os.path.normpath(d)) for d in APP_DIRS if os.path.isdir(d)]
        if not any(norm.startswith(r + os.sep) for r in allowed_roots) or not norm.endswith(".desktop") or not os.path.isfile(norm):
            out_json({"ok": False, "error": "Invalid application desktop file."})
            return 1
        fid = os.path.basename(norm)
        if not DESKTOP_ID_RE.match(fid):
            out_json({"ok": False, "error": "Invalid desktop filename."})
            return 1
        dst = os.path.join(USER_AUTOSTART, fid)
        try:
            _update_desktop_flags(norm, dst, True)
        except OSError as e:
            out_json({"ok": False, "error": str(e)})
            return 1
        out_json({"ok": True, "id": fid})
        return 0

    clean_name = (name or "").replace("\n", " ").replace("\r", " ").strip()
    clean_exec = (exec_cmd or "").replace("\n", " ").replace("\r", " ").strip()
    clean_comment = (comment or "").replace("\n", " ").replace("\r", " ").strip()
    if not clean_name or not clean_exec:
        out_json({"ok": False, "error": "Name and command are required."})
        return 1

    slug = re.sub(r"[^a-z0-9]+", "-", clean_name.lower()).strip("-") or "custom"
    base_id = f"startup-{slug[:36]}"
    fid = f"{base_id}.desktop"
    n = 2
    while os.path.exists(os.path.join(USER_AUTOSTART, fid)):
        fid = f"{base_id}-{n}.desktop"
        n += 1

    lines = [
        "[Desktop Entry]",
        "Type=Application",
        "Version=1.0",
        f"Name={clean_name}",
        f"Exec={clean_exec}",
    ]
    if clean_comment:
        lines.append(f"Comment={clean_comment}")
    lines.append("X-GNOME-Autostart-enabled=true")
    lines.append("Hidden=false")

    try:
        with open(os.path.join(USER_AUTOSTART, fid), "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
    except OSError as e:
        out_json({"ok": False, "error": str(e)})
        return 1
    out_json({"ok": True, "id": fid})
    return 0


def cmd_remove_autostart(fid):
    if not DESKTOP_ID_RE.match(fid):
        out_json({"ok": False, "error": "Invalid desktop entry id."})
        return 1
    user_path = os.path.join(USER_AUTOSTART, fid)
    if not os.path.isfile(user_path):
        out_json({"ok": False, "error": "User autostart file does not exist."})
        return 1
    try:
        os.remove(user_path)
    except OSError as e:
        out_json({"ok": False, "error": str(e)})
        return 1
    out_json({"ok": True, "id": fid})
    return 0


def cmd_service_action(unit, action):
    if not UNIT_RE.match(unit):
        out_json({"ok": False, "error": "Invalid systemd unit name."})
        return 1
    if action not in ALLOWED_ACTIONS:
        out_json({"ok": False, "error": "Unsupported action."})
        return 1
    systemctl = shutil.which("systemctl")
    if not systemctl:
        out_json({"ok": False, "error": "systemctl is not installed."})
        return 1
    try:
        res = subprocess.run(
            [systemctl, "--user", action, unit],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=15
        )
    except subprocess.TimeoutExpired:
        out_json({"ok": False, "error": "systemctl timed out."})
        return 1
    except Exception as e:
        out_json({"ok": False, "error": str(e)})
        return 1
    if res.returncode != 0:
        msg = (res.stderr or res.stdout or f"systemctl {action} failed").strip()
        out_json({"ok": False, "error": msg})
        return 1
    out_json({"ok": True, "unit": unit, "action": action})
    return 0


def cmd_service_logs(unit, lines):
    if not UNIT_RE.match(unit):
        out_json({"ok": False, "error": "Invalid systemd unit name."})
        return 1
    journalctl = shutil.which("journalctl")
    if not journalctl:
        out_json({"ok": False, "error": "journalctl is not installed."})
        return 1
    cnt = max(10, min(200, int(lines)))
    try:
        res = subprocess.run(
            [journalctl, "--user", "-u", unit, "-n", str(cnt), "--no-pager", "--output=short-iso"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=10
        )
    except Exception as e:
        out_json({"ok": False, "error": str(e)})
        return 1
    if res.returncode != 0:
        err = (res.stderr or res.stdout or f"journalctl exited with status {res.returncode}").strip()
        out_json({"ok": False, "unit": unit, "error": err})
        return 1
    text = (res.stdout or "").strip()
    out_json({"ok": True, "unit": unit, "logs": text})
    return 0


def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list")
    sub.add_parser("list-apps")

    p_tog = sub.add_parser("toggle-autostart")
    p_tog.add_argument("--id", required=True)
    p_tog.add_argument("--enable", type=int, required=True)

    p_add = sub.add_parser("add-autostart")
    p_add.add_argument("--from-desktop", default="")
    p_add.add_argument("--name", default="")
    p_add.add_argument("--exec", dest="exec_cmd", default="")
    p_add.add_argument("--comment", default="")

    p_rem = sub.add_parser("remove-autostart")
    p_rem.add_argument("--id", required=True)

    p_svc = sub.add_parser("service-action")
    p_svc.add_argument("--unit", required=True)
    p_svc.add_argument("--action", required=True)

    p_log = sub.add_parser("service-logs")
    p_log.add_argument("--unit", required=True)
    p_log.add_argument("--lines", type=int, default=40)

    args = p.parse_args()
    if args.cmd == "list":
        return cmd_list()
    if args.cmd == "list-apps":
        return cmd_list_apps()
    if args.cmd == "toggle-autostart":
        return cmd_toggle_autostart(args.id, bool(args.enable))
    if args.cmd == "add-autostart":
        return cmd_add_autostart(args.from_desktop, args.name, args.exec_cmd, args.comment)
    if args.cmd == "remove-autostart":
        return cmd_remove_autostart(args.id)
    if args.cmd == "service-action":
        return cmd_service_action(args.unit, args.action)
    if args.cmd == "service-logs":
        return cmd_service_logs(args.unit, args.lines)
    return 1


if __name__ == "__main__":
    sys.exit(main())
