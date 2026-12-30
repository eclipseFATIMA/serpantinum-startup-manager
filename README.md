# Startup & Services Manager

A dedicated **Settings → Plugins → Startup** tab for Serpantinum to manage your XDG autostart applications and `systemd --user` services without touching the terminal.

## Features

- **XDG Autostart Manager**:
  - View all `~/.config/autostart` and `/etc/xdg/autostart` entries with live search.
  - Enable or disable any app with one click (system entries are safely overridden in `~/.config/autostart` using `Hidden=true` — never modifies `/etc`, never requires root).
  - Add any installed desktop application (including Flatpaks) or create a custom startup command right inside Settings.
  - Delete user-created startup entries cleanly.
- **Systemd User Services (`systemctl --user`)**:
  - Filter services by **All**, **Running**, **Enabled**, or **Failed** (failed units bubble straight to the top).
  - One-click **Start**, **Stop**, **Restart**, and **Enable / Disable** autostart.
  - Inline **Journal Logs** (`journalctl --user`) viewer with one-click Copy.
- **Zero Background Overhead**: Only queries the session when you open the Startup settings tab — zero background timers or polling.
- **Works on Every Compositor**: Compatible with Hyprland, Niri, Sway, MangoWC, and Umbriel.

## Requirements

- `python3`
- `systemctl` & `journalctl` (optional, for the User Services section)

## License

MIT
