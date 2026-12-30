import QtQuick
import qs.sdk

PluginMain {
    id: root

    readonly property bool canExec: !!(plugin && plugin.permissions && plugin.permissions.has("exec"))
    readonly property bool canClipboard: !!(plugin && plugin.permissions && plugin.permissions.has("clipboard") && plugin.clipboard)
    readonly property bool showSystemAutostart: plugin ? (plugin.setting("showSystemAutostart", true) !== false) : true
    readonly property int logLines: plugin ? Math.max(15, Math.min(150, Number(plugin.setting("logLines", 40)) || 40)) : 40

    property bool loading: false
    property bool appsLoading: false
    property bool logsLoading: false
    property bool hasSystemd: true
    property bool hasJournalctl: true
    property string busyKey: ""
    property string errorText: ""

    property var autostart: []
    property var services: []
    property var installedApps: []
    property var counts: ({
        autostartEnabled: 0,
        autostartTotal: 0,
        servicesRunning: 0,
        servicesFailed: 0,
        servicesEnabled: 0,
        servicesTotal: 0
    })

    property string activeLogsUnit: ""
    property string activeLogsText: ""

    property bool _unloading: false
    property int _refreshSeq: 0

    function _helperPath() {
        return plugin ? (plugin.path + "/startup_ctl.py") : "";
    }

    function copyText(text) {
        var s = String(text || "");
        if (s !== "" && plugin && canClipboard) plugin.clipboard.copy(s);
    }

    function refresh() {
        if (!plugin || _unloading) return;
        if (!canExec) {
            autostart = [];
            services = [];
            installedApps = [];
            counts = { autostartEnabled: 0, autostartTotal: 0, servicesRunning: 0, servicesFailed: 0, servicesEnabled: 0, servicesTotal: 0 };
            errorText = plugin.t("err_no_exec", "Allow the exec permission to inspect and manage startup apps and user services.");
            return;
        }
        var seq = ++_refreshSeq;
        loading = true;
        errorText = "";
        plugin.exec(["python3", _helperPath(), "list"], function(code, stdout) {
            if (_unloading || seq !== _refreshSeq) return;
            loading = false;
            if (code !== 0 || !stdout) {
                errorText = plugin.t("err_load_failed", "Could not read startup apps and services.");
                return;
            }
            try {
                var d = JSON.parse(String(stdout).trim());
                if (!d || !d.ok) {
                    errorText = (d && d.error) ? String(d.error) : plugin.t("err_load_failed", "Could not read startup apps and services.");
                    return;
                }
                autostart = Array.isArray(d.autostart) ? d.autostart : [];
                services = Array.isArray(d.services) ? d.services : [];
                hasSystemd = !!d.hasSystemd;
                hasJournalctl = !!d.hasJournalctl;
                if (d.counts) counts = d.counts;
            } catch (e) {
                errorText = plugin.t("err_load_failed", "Could not read startup apps and services.");
            }
        });
    }

    function loadInstalledApps() {
        if (!plugin || !canExec || appsLoading || _unloading) return;
        appsLoading = true;
        plugin.exec(["python3", _helperPath(), "list-apps"], function(code, stdout) {
            if (_unloading) return;
            appsLoading = false;
            if (code !== 0 || !stdout) return;
            try {
                var d = JSON.parse(String(stdout).trim());
                if (d && d.ok && Array.isArray(d.apps)) {
                    installedApps = d.apps;
                }
            } catch (e) {}
        });
    }

    function toggleAutostart(id, enable) {
        if (!plugin || !canExec || busyKey !== "" || _unloading) return;
        var cleanId = String(id || "").trim();
        if (!cleanId) return;
        busyKey = "auto:" + cleanId;
        errorText = "";
        plugin.exec(
            ["python3", _helperPath(), "toggle-autostart", "--id", cleanId, "--enable", enable ? "1" : "0"],
            function(code, stdout) {
                if (_unloading) return;
                busyKey = "";
                var d = null;
                try { d = JSON.parse(String(stdout || "").trim()); } catch (e) {}
                if (code !== 0 || !d || !d.ok) {
                    errorText = (d && d.error) ? String(d.error) : plugin.t("err_action_failed", "Action failed.");
                    return;
                }
                refresh();
            }
        );
    }

    function addAutostartApp(desktopPath) {
        if (!plugin || !canExec || busyKey !== "" || _unloading) return;
        var p = String(desktopPath || "").trim();
        if (!p) return;
        busyKey = "add";
        errorText = "";
        plugin.exec(
            ["python3", _helperPath(), "add-autostart", "--from-desktop", p],
            function(code, stdout) {
                if (_unloading) return;
                busyKey = "";
                var d = null;
                try { d = JSON.parse(String(stdout || "").trim()); } catch (e) {}
                if (code !== 0 || !d || !d.ok) {
                    errorText = (d && d.error) ? String(d.error) : plugin.t("err_action_failed", "Action failed.");
                    return;
                }
                refresh();
                loadInstalledApps();
            }
        );
    }

    function addCustomAutostart(name, execCmd, comment) {
        if (!plugin || !canExec || busyKey !== "" || _unloading) return;
        var n = String(name || "").trim();
        var ex = String(execCmd || "").trim();
        if (!n || !ex) return;
        busyKey = "add";
        errorText = "";
        plugin.exec(
            ["python3", _helperPath(), "add-autostart", "--name", n, "--exec", ex, "--comment", String(comment || "").trim()],
            function(code, stdout) {
                if (_unloading) return;
                busyKey = "";
                var d = null;
                try { d = JSON.parse(String(stdout || "").trim()); } catch (e) {}
                if (code !== 0 || !d || !d.ok) {
                    errorText = (d && d.error) ? String(d.error) : plugin.t("err_action_failed", "Action failed.");
                    return;
                }
                refresh();
            }
        );
    }

    function removeAutostart(id) {
        if (!plugin || !canExec || busyKey !== "" || _unloading) return;
        var cleanId = String(id || "").trim();
        if (!cleanId) return;
        busyKey = "auto:" + cleanId;
        errorText = "";
        plugin.exec(
            ["python3", _helperPath(), "remove-autostart", "--id", cleanId],
            function(code, stdout) {
                if (_unloading) return;
                busyKey = "";
                var d = null;
                try { d = JSON.parse(String(stdout || "").trim()); } catch (e) {}
                if (code !== 0 || !d || !d.ok) {
                    errorText = (d && d.error) ? String(d.error) : plugin.t("err_action_failed", "Action failed.");
                    return;
                }
                refresh();
            }
        );
    }

    function serviceAction(unit, action) {
        if (!plugin || !canExec || busyKey !== "" || _unloading) return;
        var u = String(unit || "").trim();
        var act = String(action || "").trim();
        if (!u || !act) return;
        busyKey = "svc:" + u;
        errorText = "";
        plugin.exec(
            ["python3", _helperPath(), "service-action", "--unit", u, "--action", act],
            function(code, stdout) {
                if (_unloading) return;
                busyKey = "";
                var d = null;
                try { d = JSON.parse(String(stdout || "").trim()); } catch (e) {}
                if (code !== 0 || !d || !d.ok) {
                    errorText = (d && d.error) ? String(d.error) : plugin.t("err_action_failed", "Action failed.");
                    return;
                }
                refresh();
                if (activeLogsUnit === u) fetchLogs(u);
            }
        );
    }

    function toggleLogs(unit) {
        var u = String(unit || "").trim();
        if (!u) return;
        if (activeLogsUnit === u) {
            activeLogsUnit = "";
            activeLogsText = "";
            return;
        }
        fetchLogs(u);
    }

    function fetchLogs(unit) {
        if (!plugin || !canExec || _unloading) return;
        var u = String(unit || "").trim();
        if (!u) return;
        activeLogsUnit = u;
        activeLogsText = "";
        logsLoading = true;
        plugin.exec(
            ["python3", _helperPath(), "service-logs", "--unit", u, "--lines", String(logLines)],
            function(code, stdout) {
                if (_unloading || activeLogsUnit !== u) return;
                logsLoading = false;
                if (code !== 0 || !stdout) {
                    activeLogsText = plugin.t("logs_failed", "Could not load journal logs.");
                    return;
                }
                try {
                    var d = JSON.parse(String(stdout).trim());
                    if (d && d.ok) {
                        activeLogsText = String(d.logs || "");
                    } else {
                        activeLogsText = (d && d.error) ? String(d.error) : plugin.t("logs_failed", "Could not load journal logs.");
                    }
                } catch (e) {
                    activeLogsText = plugin.t("logs_failed", "Could not load journal logs.");
                }
            }
        );
    }

    Ipc {
        function refresh(): string {
            root.refresh();
            return "ok";
        }
        function toggleAutostart(id, enabled): string {
            var en = String(enabled) === "1" || String(enabled).toLowerCase() === "true";
            root.toggleAutostart(String(id || ""), en);
            return "ok";
        }
        function serviceAction(unit, action): string {
            root.serviceAction(String(unit || ""), String(action || ""));
            return "ok";
        }
        function status(): string {
            return JSON.stringify({
                counts: root.counts,
                hasSystemd: root.hasSystemd,
                loading: root.loading
            });
        }
    }

    onCanExecChanged: {
        if (!canExec) {
            autostart = [];
            services = [];
            installedApps = [];
            activeLogsUnit = "";
            activeLogsText = "";
        }
    }

    onUnloading: {
        _unloading = true;
    }
}
