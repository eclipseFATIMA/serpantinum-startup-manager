import QtQuick
import QtQuick.Layouts
import qs.sdk

SettingsTab {
    id: root

    spacing: root.s(8)

    readonly property var mainObj: plugin ? plugin.main : null
    readonly property var themeObj: plugin ? plugin.theme : null
    readonly property real cardRadius: themeObj ? themeObj.borderRadius : 12

    readonly property bool canExec: mainObj ? mainObj.canExec : false
    readonly property bool canClipboard: mainObj ? mainObj.canClipboard : false
    readonly property bool loading: mainObj ? mainObj.loading : false
    readonly property bool appsLoading: mainObj ? mainObj.appsLoading : false
    readonly property bool logsLoading: mainObj ? mainObj.logsLoading : false
    readonly property bool hasSystemd: mainObj ? mainObj.hasSystemd : true
    readonly property bool hasJournalctl: mainObj ? mainObj.hasJournalctl : true
    readonly property bool showSystemAuto: mainObj ? mainObj.showSystemAutostart : true
    readonly property string busyKey: mainObj ? mainObj.busyKey : ""
    readonly property string errMsg: mainObj ? mainObj.errorText : ""
    readonly property var counts: mainObj ? mainObj.counts : ({ autostartEnabled: 0, autostartTotal: 0, servicesRunning: 0, servicesFailed: 0, servicesEnabled: 0, servicesTotal: 0 })

    // View state
    property string section: "autostart" // "autostart" | "services"
    property string svcFilter: "all"     // "all" | "active" | "enabled" | "failed"
    property string searchQuery: ""
    property bool showAddPanel: false
    property string addMode: "apps"      // "apps" | "custom"
    property string appSearchQuery: ""
    property bool copiedLogs: false

    function tr(key, fallback) {
        return (plugin && plugin.t) ? plugin.t(key, fallback) : fallback;
    }

    function _norm(s) {
        return String(s || "").toLowerCase().trim();
    }

    readonly property var visibleAutostart: {
        var list = (mainObj && mainObj.autostart) ? mainObj.autostart : [];
        var q = root._norm(root.searchQuery);
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var it = list[i];
            if (!root.showSystemAuto && it.source === "system") continue;
            if (q !== "") {
                var hay = (it.name + " " + it.comment + " " + it.exec + " " + it.id).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(it);
        }
        return out;
    }

    readonly property var visibleServices: {
        var list = (mainObj && mainObj.services) ? mainObj.services : [];
        var q = root._norm(root.searchQuery);
        var f = root.svcFilter;
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var s = list[i];
            if (f === "active" && !s.isActive) continue;
            if (f === "enabled" && !s.isEnabled) continue;
            if (f === "failed" && !s.isFailed) continue;
            if (q !== "") {
                var hay = (s.name + " " + s.unit + " " + s.description + " " + s.subState).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(s);
        }
        return out;
    }

    readonly property var filteredApps: {
        var list = (mainObj && mainObj.installedApps) ? mainObj.installedApps : [];
        var q = root._norm(root.appSearchQuery);
        var out = [];
        for (var i = 0; i < list.length && out.length < 30; i++) {
            var a = list[i];
            if (q !== "") {
                var hay = (a.name + " " + a.comment + " " + a.exec).toLowerCase();
                if (hay.indexOf(q) < 0) continue;
            }
            out.push(a);
        }
        return out;
    }

    function _svcColor(svc) {
        if (!root.themeObj) return "#cdd6f4";
        if (svc.isFailed) return root.themeObj.red;
        if (svc.isActive) return root.themeObj.green;
        if (svc.activeState === "activating" || svc.activeState === "reloading") return root.themeObj.peach;
        return root.themeObj.subtext0;
    }

    function _summaryText() {
        if (!root.canExec) return root.tr("err_no_exec", "Allow the exec permission to inspect and manage startup apps and user services.");
        if (root.loading && root.counts.autostartTotal === 0 && root.counts.servicesTotal === 0) {
            return root.tr("loading", "Loading startup entries and services...");
        }
        var p1 = root.counts.autostartEnabled + " " + root.tr("sum_autostart", "in autostart");
        var p2 = root.counts.servicesRunning + " " + root.tr("sum_running", "services running");
        var res = p1 + "  •  " + p2;
        if (root.counts.servicesFailed > 0) {
            res += "  •  " + root.counts.servicesFailed + " " + root.tr("sum_failed", "failed");
        }
        return res;
    }

    Timer {
        id: copiedTimer
        interval: 1800
        repeat: false
        onTriggered: root.copiedLogs = false
    }

    onActiveChanged: {
        if (active && root.mainObj) root.mainObj.refresh();
    }
    Component.onCompleted: {
        if (root.active && root.mainObj) root.mainObj.refresh();
    }

    // 1. Header card
    PluginCard {
        Layout.fillWidth: true
        implicitHeight: headerRow.implicitHeight + root.s(24)
        baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"

        RowLayout {
            id: headerRow
            anchors.fill: parent
            anchors.margins: root.s(12)
            spacing: root.s(12)

            Rectangle {
                width: root.s(38)
                height: root.s(38)
                radius: root.cardRadius
                color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                PluginIcon {
                    anchors.centerIn: parent
                    text: "󰑣"
                    font.pixelSize: Math.round(root.s(20))
                    color: root.themeObj ? root.themeObj.blue : "#89b4fa"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: root.s(2)

                PluginText {
                    Layout.fillWidth: true
                    text: root.tr("header_title", "Startup and services")
                    textFormat: Text.PlainText
                    font.pixelSize: Math.round(root.s(15))
                    font.bold: true
                    elide: Text.ElideRight
                }

                PluginText {
                    Layout.fillWidth: true
                    text: root._summaryText()
                    textFormat: Text.PlainText
                    font.pixelSize: Math.round(root.s(12))
                    color: root.counts.servicesFailed > 0
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                    wrapMode: Text.WordWrap
                }
            }

            PluginButton {
                icon: "󰑐"
                text: root.tr("refresh", "Refresh")
                implicitHeight: Math.round(root.s(32))
                horizontalPadding: Math.round(root.s(12))
                iconFontSize: Math.round(root.s(14))
                textFontSize: Math.round(root.s(12))
                enabled: root.canExec && !root.loading
                opacity: enabled ? 1.0 : 0.6
                accentColor: root.themeObj ? root.themeObj.surface1 : "#45475a"
                textColor: root.themeObj ? root.themeObj.text : "#cdd6f4"
                onClicked: if (root.mainObj) root.mainObj.refresh()
            }
        }
    }

    // Error banner
    PluginCard {
        visible: root.errMsg !== ""
        Layout.fillWidth: true
        implicitHeight: errRow.implicitHeight + root.s(20)
        baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"

        RowLayout {
            id: errRow
            anchors.fill: parent
            anchors.margins: root.s(10)
            spacing: root.s(8)

            PluginIcon {
                text: "󰀦"
                font.pixelSize: Math.round(root.s(16))
                color: root.themeObj ? root.themeObj.red : "#f38ba8"
            }

            PluginText {
                Layout.fillWidth: true
                text: root.errMsg
                textFormat: Text.PlainText
                font.pixelSize: Math.round(root.s(12))
                color: root.themeObj ? root.themeObj.red : "#f38ba8"
                wrapMode: Text.WordWrap
            }
        }
    }

    // 2. Navigation tabs + search + add controls
    PluginCard {
        visible: root.canExec
        Layout.fillWidth: true
        implicitHeight: ctrlCol.implicitHeight + root.s(24)
        baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"

        ColumnLayout {
            id: ctrlCol
            anchors.fill: parent
            anchors.margins: root.s(12)
            spacing: root.s(10)

            // Section switcher (Autostart / User services)
            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(8)

                PluginButton {
                    readonly property bool selected: root.section === "autostart"
                    Layout.fillWidth: true
                    implicitHeight: Math.round(root.s(36))
                    icon: "󰀻"
                    text: root.tr("sec_autostart", "Autostart apps") + " (" + root.counts.autostartEnabled + "/" + root.counts.autostartTotal + ")"
                    iconFontSize: Math.round(root.s(15))
                    textFontSize: Math.round(root.s(12))
                    accentColor: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (root.themeObj ? root.themeObj.surface1 : "#45475a")
                    textColor: selected
                        ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                    onClicked: root.section = "autostart"
                }

                PluginButton {
                    readonly property bool selected: root.section === "services"
                    Layout.fillWidth: true
                    implicitHeight: Math.round(root.s(36))
                    icon: "󰒓"
                    text: root.tr("sec_services", "User services") + " (" + root.counts.servicesRunning + ")"
                        + (root.counts.servicesFailed > 0 ? (" · " + root.counts.servicesFailed + "!") : "")
                    iconFontSize: Math.round(root.s(15))
                    textFontSize: Math.round(root.s(12))
                    accentColor: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (root.themeObj ? root.themeObj.surface1 : "#45475a")
                    textColor: selected
                        ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                        : (root.counts.servicesFailed > 0
                            ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                            : (root.themeObj ? root.themeObj.text : "#cdd6f4"))
                    onClicked: {
                        root.section = "services";
                        root.showAddPanel = false;
                    }
                }
            }

            // Search bar + Add button
            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(8)

                PluginInput {
                    id: searchField
                    Layout.fillWidth: true
                    implicitHeight: Math.round(root.s(34))
                    fontPixelSize: Math.round(root.s(12))
                    placeholderText: root.section === "autostart"
                        ? root.tr("search_autostart", "Filter startup apps...")
                        : root.tr("search_services", "Filter systemd user services...")
                    onTextChanged: root.searchQuery = text
                }

                PluginButton {
                    visible: root.section === "autostart"
                    icon: root.showAddPanel ? "󰅖" : "󰐕"
                    text: root.showAddPanel ? root.tr("close", "Close") : root.tr("add_app", "Add")
                    implicitHeight: Math.round(root.s(34))
                    horizontalPadding: Math.round(root.s(12))
                    iconFontSize: Math.round(root.s(14))
                    textFontSize: Math.round(root.s(12))
                    accentColor: root.showAddPanel
                        ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                        : (root.themeObj ? root.themeObj.blue : "#89b4fa")
                    textColor: root.showAddPanel
                        ? (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        : (root.themeObj ? root.themeObj.base : "#1e1e2e")
                    onClicked: {
                        root.showAddPanel = !root.showAddPanel;
                        if (root.showAddPanel && root.addMode === "apps" && root.mainObj) {
                            root.mainObj.loadInstalledApps();
                        }
                    }
                }
            }

            // Service status filter chips
            RowLayout {
                visible: root.section === "services"
                Layout.fillWidth: true
                spacing: root.s(6)

                Repeater {
                    model: [
                        { id: "all", label: root.tr("f_all", "All") + " (" + root.counts.servicesTotal + ")" },
                        { id: "active", label: root.tr("f_active", "Running") + " (" + root.counts.servicesRunning + ")" },
                        { id: "enabled", label: root.tr("f_enabled", "Enabled") + " (" + root.counts.servicesEnabled + ")" },
                        { id: "failed", label: root.tr("f_failed", "Failed") + " (" + root.counts.servicesFailed + ")" }
                    ]

                    PluginButton {
                        required property var modelData
                        readonly property bool selected: root.svcFilter === modelData.id
                        readonly property bool isFailWarn: modelData.id === "failed" && root.counts.servicesFailed > 0

                        Layout.fillWidth: true
                        implicitHeight: Math.round(root.s(28))
                        horizontalPadding: Math.round(root.s(8))
                        text: modelData.label
                        textFontSize: Math.round(root.s(11))
                        accentColor: selected
                            ? (isFailWarn
                                ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                                : (root.themeObj ? root.themeObj.blue : "#89b4fa"))
                            : (root.themeObj ? root.themeObj.surface1 : "#45475a")
                        textColor: selected
                            ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                            : (isFailWarn
                                ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4"))
                        onClicked: root.svcFilter = modelData.id
                    }
                }
            }
        }
    }

    // 3. Collapsible add startup app panel
    PluginCard {
        visible: root.canExec && root.section === "autostart" && root.showAddPanel
        Layout.fillWidth: true
        implicitHeight: addCol.implicitHeight + root.s(24)
        baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"

        ColumnLayout {
            id: addCol
            anchors.fill: parent
            anchors.margins: root.s(12)
            spacing: root.s(10)

            // Mode toggle: Installed apps vs Custom command
            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(6)

                PluginButton {
                    readonly property bool selected: root.addMode === "apps"
                    Layout.fillWidth: true
                    implicitHeight: Math.round(root.s(30))
                    icon: "󰀻"
                    text: root.tr("add_from_apps", "Installed apps")
                    iconFontSize: Math.round(root.s(13))
                    textFontSize: Math.round(root.s(11))
                    accentColor: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (root.themeObj ? root.themeObj.surface1 : "#45475a")
                    textColor: selected
                        ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                    onClicked: {
                        root.addMode = "apps";
                        if (root.mainObj) root.mainObj.loadInstalledApps();
                    }
                }

                PluginButton {
                    readonly property bool selected: root.addMode === "custom"
                    Layout.fillWidth: true
                    implicitHeight: Math.round(root.s(30))
                    icon: "󰆍"
                    text: root.tr("add_custom_cmd", "Custom command")
                    iconFontSize: Math.round(root.s(13))
                    textFontSize: Math.round(root.s(11))
                    accentColor: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (root.themeObj ? root.themeObj.surface1 : "#45475a")
                    textColor: selected
                        ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                    onClicked: root.addMode = "custom"
                }
            }

            // Mode A: Installed applications picker
            ColumnLayout {
                visible: root.addMode === "apps"
                Layout.fillWidth: true
                spacing: root.s(8)

                PluginInput {
                    id: appSearchInput
                    Layout.fillWidth: true
                    implicitHeight: Math.round(root.s(32))
                    fontPixelSize: Math.round(root.s(12))
                    placeholderText: root.tr("search_installed", "Search installed applications...")
                    onTextChanged: root.appSearchQuery = text
                }

                PluginText {
                    visible: root.appsLoading
                    text: root.tr("loading_apps", "Scanning installed applications...")
                    textFormat: Text.PlainText
                    font.pixelSize: Math.round(root.s(11))
                    color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                }

                Flickable {
                    visible: !root.appsLoading && root.filteredApps.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(root.s(210), appsListCol.implicitHeight)
                    clip: true
                    contentWidth: width
                    contentHeight: appsListCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: appsListCol
                        width: parent.width
                        spacing: root.s(5)

                        Repeater {
                            model: root.filteredApps

                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: appPickRow.implicitHeight + root.s(14)
                                radius: root.cardRadius
                                color: appPickMouse.containsMouse
                                    ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                                    : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                                RowLayout {
                                    id: appPickRow
                                    anchors.fill: parent
                                    anchors.margins: root.s(7)
                                    spacing: root.s(8)

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: root.s(1)

                                        PluginText {
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            text: modelData.name
                                            textFormat: Text.PlainText
                                            font.pixelSize: Math.round(root.s(12))
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        PluginText {
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            text: modelData.comment || modelData.exec
                                            textFormat: Text.PlainText
                                            font.pixelSize: Math.round(root.s(10))
                                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                            elide: Text.ElideRight
                                        }
                                    }

                                    PluginIcon {
                                        text: "󰐕"
                                        font.pixelSize: Math.round(root.s(15))
                                        color: root.themeObj ? root.themeObj.blue : "#89b4fa"
                                    }
                                }

                                MouseArea {
                                    id: appPickMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: root.busyKey === ""
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (root.mainObj) root.mainObj.addAutostartApp(modelData.path)
                                }
                            }
                        }
                    }
                }
            }

            // Mode B: Custom command form
            ColumnLayout {
                visible: root.addMode === "custom"
                Layout.fillWidth: true
                spacing: root.s(8)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.s(8)

                    PluginInput {
                        id: customNameInput
                        Layout.fillWidth: true
                        implicitHeight: Math.round(root.s(34))
                        fontPixelSize: Math.round(root.s(12))
                        placeholderText: root.tr("custom_name_ph", "Entry name (e.g. Syncthing)")
                    }

                    PluginInput {
                        id: customExecInput
                        Layout.fillWidth: true
                        implicitHeight: Math.round(root.s(34))
                        fontPixelSize: Math.round(root.s(12))
                        placeholderText: root.tr("custom_exec_ph", "Command (e.g. /usr/bin/app --tray)")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.s(8)

                    PluginInput {
                        id: customCommentInput
                        Layout.fillWidth: true
                        implicitHeight: Math.round(root.s(34))
                        fontPixelSize: Math.round(root.s(12))
                        placeholderText: root.tr("custom_desc_ph", "Optional description")
                    }

                    PluginButton {
                        readonly property bool ready: customNameInput.text.trim() !== "" && customExecInput.text.trim() !== ""
                        text: root.tr("create_entry", "Add to startup")
                        implicitHeight: Math.round(root.s(34))
                        horizontalPadding: Math.round(root.s(14))
                        textFontSize: Math.round(root.s(12))
                        enabled: ready && root.busyKey === ""
                        opacity: enabled ? 1.0 : 0.55
                        accentColor: ready
                            ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                            : (root.themeObj ? root.themeObj.surface1 : "#45475a")
                        textColor: ready
                            ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                            : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                        onClicked: {
                            if (root.mainObj) {
                                root.mainObj.addCustomAutostart(customNameInput.text, customExecInput.text, customCommentInput.text);
                                customNameInput.text = "";
                                customExecInput.text = "";
                                customCommentInput.text = "";
                                root.showAddPanel = false;
                            }
                        }
                    }
                }
            }
        }
    }

    // 4A. Autostart entries list
    ColumnLayout {
        visible: root.canExec && root.section === "autostart"
        Layout.fillWidth: true
        spacing: root.s(6)

        PluginCard {
            visible: !root.loading && root.visibleAutostart.length === 0
            Layout.fillWidth: true
            implicitHeight: emptyAutoTxt.implicitHeight + root.s(32)
            baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"

            PluginText {
                id: emptyAutoTxt
                anchors.centerIn: parent
                width: parent.width - root.s(24)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.tr("empty_autostart", "No startup entries match your filter.")
                textFormat: Text.PlainText
                font.pixelSize: Math.round(root.s(12))
                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
            }
        }

        Repeater {
            model: root.visibleAutostart

            PluginCard {
                id: autoCard
                required property var modelData
                readonly property bool isBusy: root.busyKey === ("auto:" + modelData.id)

                Layout.fillWidth: true
                implicitHeight: autoRow.implicitHeight + root.s(22)
                baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"
                opacity: isBusy ? 0.6 : 1.0

                RowLayout {
                    id: autoRow
                    anchors.fill: parent
                    anchors.margins: root.s(11)
                    spacing: root.s(10)

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: root.s(2)

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: root.s(6)

                            PluginText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: autoCard.modelData.name
                                textFormat: Text.PlainText
                                font.pixelSize: Math.round(root.s(13))
                                font.bold: true
                                color: autoCard.modelData.enabled
                                    ? (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                    : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                id: srcBadge
                                implicitWidth: srcTxt.implicitWidth + root.s(12)
                                height: root.s(18)
                                radius: Math.min(root.s(9), root.cardRadius)
                                color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                                PluginText {
                                    id: srcTxt
                                    anchors.centerIn: parent
                                    text: autoCard.modelData.source === "user"
                                        ? root.tr("src_user", "User")
                                        : root.tr("src_system", "System")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(root.s(10))
                                    color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                }
                            }
                        }

                        PluginText {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            visible: text !== ""
                            text: autoCard.modelData.comment || autoCard.modelData.exec
                            textFormat: Text.PlainText
                            font.pixelSize: Math.round(root.s(11))
                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            elide: Text.ElideRight
                        }

                        PluginText {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            visible: autoCard.modelData.comment !== "" && autoCard.modelData.exec !== ""
                            text: autoCard.modelData.exec
                            textFormat: Text.PlainText
                            font.pixelSize: Math.round(root.s(10))
                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            elide: Text.ElideRight
                        }
                    }

                    // Remove button (only for user-owned entries)
                    PluginIconButton {
                        visible: autoCard.modelData.source === "user"
                        icon: "󰩹"
                        size: Math.round(root.s(30))
                        iconFontSize: Math.round(root.s(14))
                        accentColor: root.themeObj ? root.themeObj.surface1 : "#45475a"
                        textColor: root.themeObj ? root.themeObj.red : "#f38ba8"
                        enabled: root.busyKey === ""
                        onClicked: if (root.mainObj) root.mainObj.removeAutostart(autoCard.modelData.id)
                    }

                    // SDK PluginSwitch
                    PluginSwitch {
                        id: autoSwitch
                        Layout.alignment: Qt.AlignVCenter
                        enabled: root.busyKey === ""
                        checked: autoCard.modelData.enabled
                        accentColor: root.themeObj ? root.themeObj.blue : "#89b4fa"
                        baseColor: root.themeObj ? root.themeObj.surface1 : "#45475a"
                        onToggled: function(val) {
                            if (root.mainObj) root.mainObj.toggleAutostart(autoCard.modelData.id, val);
                            autoSwitch.checked = Qt.binding(function() { return autoCard.modelData.enabled; });
                        }
                    }
                }
            }
        }
    }

    // 4B. Systemd user services list
    ColumnLayout {
        visible: root.canExec && root.section === "services"
        Layout.fillWidth: true
        spacing: root.s(6)

        PluginCard {
            visible: !root.hasSystemd
            Layout.fillWidth: true
            implicitHeight: noSysTxt.implicitHeight + root.s(32)
            baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"

            PluginText {
                id: noSysTxt
                anchors.centerIn: parent
                width: parent.width - root.s(24)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.tr("no_systemd", "systemd user session (systemctl --user) was not detected on this system.")
                textFormat: Text.PlainText
                font.pixelSize: Math.round(root.s(12))
                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
            }
        }

        PluginCard {
            visible: root.hasSystemd && !root.loading && root.visibleServices.length === 0
            Layout.fillWidth: true
            implicitHeight: emptySvcTxt.implicitHeight + root.s(32)
            baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"

            PluginText {
                id: emptySvcTxt
                anchors.centerIn: parent
                width: parent.width - root.s(24)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.tr("empty_services", "No systemd user services match your filter.")
                textFormat: Text.PlainText
                font.pixelSize: Math.round(root.s(12))
                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
            }
        }

        Repeater {
            model: root.hasSystemd ? root.visibleServices : []

            PluginCard {
                id: svcCard
                required property var modelData
                readonly property bool isBusy: root.busyKey === ("svc:" + modelData.unit)
                readonly property bool logsOpen: root.mainObj && root.mainObj.activeLogsUnit === modelData.unit
                readonly property color stColor: root._svcColor(modelData)

                Layout.fillWidth: true
                implicitHeight: svcCol.implicitHeight + root.s(22)
                baseColor: root.themeObj ? root.themeObj.surface0 : "#313244"
                opacity: isBusy ? 0.6 : 1.0

                ColumnLayout {
                    id: svcCol
                    anchors.fill: parent
                    anchors.margins: root.s(11)
                    spacing: root.s(8)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.s(10)

                        Rectangle {
                            width: root.s(9)
                            height: root.s(9)
                            radius: root.s(5)
                            color: svcCard.stColor
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: root.s(2)

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: root.s(6)

                                PluginText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: svcCard.modelData.name
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(root.s(13))
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    implicitWidth: stPillTxt.implicitWidth + root.s(12)
                                    height: root.s(18)
                                    radius: Math.min(root.s(9), root.cardRadius)
                                    color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                                    PluginText {
                                        id: stPillTxt
                                        anchors.centerIn: parent
                                        text: svcCard.modelData.subState || svcCard.modelData.activeState
                                        textFormat: Text.PlainText
                                        font.pixelSize: Math.round(root.s(10))
                                        font.bold: svcCard.modelData.isActive || svcCard.modelData.isFailed
                                        color: svcCard.stColor
                                    }
                                }

                                Rectangle {
                                    implicitWidth: ufPillTxt.implicitWidth + root.s(12)
                                    height: root.s(18)
                                    radius: Math.min(root.s(9), root.cardRadius)
                                    color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                                    PluginText {
                                        id: ufPillTxt
                                        anchors.centerIn: parent
                                        text: svcCard.modelData.unitFileState
                                        textFormat: Text.PlainText
                                        font.pixelSize: Math.round(root.s(10))
                                        color: svcCard.modelData.isEnabled
                                            ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                                            : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                                    }
                                }
                            }

                            PluginText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                visible: svcCard.modelData.description !== ""
                                text: svcCard.modelData.description
                                textFormat: Text.PlainText
                                font.pixelSize: Math.round(root.s(11))
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Action buttons row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.s(6)

                        PluginButton {
                            icon: svcCard.modelData.isActive ? "󰓛" : "󰐊"
                            text: svcCard.modelData.isActive ? root.tr("act_stop", "Stop") : root.tr("act_start", "Start")
                            implicitHeight: Math.round(root.s(26))
                            horizontalPadding: Math.round(root.s(10))
                            iconFontSize: Math.round(root.s(12))
                            textFontSize: Math.round(root.s(11))
                            accentColor: root.themeObj ? root.themeObj.surface1 : "#45475a"
                            textColor: svcCard.modelData.isActive
                                ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                                : (root.themeObj ? root.themeObj.green : "#a6e3a1")
                            enabled: root.busyKey === ""
                            onClicked: if (root.mainObj) root.mainObj.serviceAction(svcCard.modelData.unit, svcCard.modelData.isActive ? "stop" : "start")
                        }

                        PluginButton {
                            icon: "󰜉"
                            text: root.tr("act_restart", "Restart")
                            implicitHeight: Math.round(root.s(26))
                            horizontalPadding: Math.round(root.s(10))
                            iconFontSize: Math.round(root.s(12))
                            textFontSize: Math.round(root.s(11))
                            accentColor: root.themeObj ? root.themeObj.surface1 : "#45475a"
                            textColor: root.themeObj ? root.themeObj.text : "#cdd6f4"
                            enabled: root.busyKey === ""
                            onClicked: if (root.mainObj) root.mainObj.serviceAction(svcCard.modelData.unit, "restart")
                        }

                        PluginButton {
                            visible: svcCard.modelData.canToggleEnable
                            icon: "󰐥"
                            text: svcCard.modelData.isEnabled
                                ? root.tr("act_disable", "Disable")
                                : root.tr("act_enable", "Enable")
                            implicitHeight: Math.round(root.s(26))
                            horizontalPadding: Math.round(root.s(10))
                            iconFontSize: Math.round(root.s(12))
                            textFontSize: Math.round(root.s(11))
                            accentColor: root.themeObj ? root.themeObj.surface1 : "#45475a"
                            textColor: svcCard.modelData.isEnabled
                                ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                            enabled: root.busyKey === ""
                            onClicked: if (root.mainObj) root.mainObj.serviceAction(svcCard.modelData.unit, svcCard.modelData.isEnabled ? "disable" : "enable")
                        }

                        Item { Layout.fillWidth: true }

                        PluginButton {
                            visible: root.hasJournalctl
                            icon: "󰈙"
                            text: root.tr("act_logs", "Logs")
                            implicitHeight: Math.round(root.s(26))
                            horizontalPadding: Math.round(root.s(10))
                            iconFontSize: Math.round(root.s(12))
                            textFontSize: Math.round(root.s(11))
                            accentColor: svcCard.logsOpen
                                ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                                : (root.themeObj ? root.themeObj.surface1 : "#45475a")
                            textColor: svcCard.logsOpen
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                            onClicked: if (root.mainObj) root.mainObj.toggleLogs(svcCard.modelData.unit)
                        }
                    }

                    // Expandable journal log viewer
                    Rectangle {
                        visible: svcCard.logsOpen
                        Layout.fillWidth: true
                        implicitHeight: logInner.implicitHeight + root.s(16)
                        radius: root.cardRadius
                        color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                        ColumnLayout {
                            id: logInner
                            anchors.fill: parent
                            anchors.margins: root.s(8)
                            spacing: root.s(6)

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.s(6)

                                PluginText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: "journalctl --user -u " + svcCard.modelData.unit
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(root.s(10))
                                    color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                    elide: Text.ElideRight
                                }

                                PluginButton {
                                    visible: root.mainObj && root.mainObj.activeLogsText !== ""
                                    icon: root.copiedLogs ? "󰄬" : "󰆏"
                                    text: root.copiedLogs ? root.tr("copied", "Copied") : root.tr("copy", "Copy")
                                    implicitHeight: Math.round(root.s(24))
                                    horizontalPadding: Math.round(root.s(9))
                                    iconFontSize: Math.round(root.s(11))
                                    textFontSize: Math.round(root.s(10))
                                    enabled: root.canClipboard
                                    opacity: root.canClipboard ? 1.0 : 0.5
                                    accentColor: root.copiedLogs
                                        ? (root.themeObj ? root.themeObj.green : "#a6e3a1")
                                        : (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                    textColor: root.copiedLogs
                                        ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                    onClicked: {
                                        if (root.mainObj && root.mainObj.copyText(root.mainObj.activeLogsText)) {
                                            root.copiedLogs = true;
                                            copiedTimer.restart();
                                        }
                                    }
                                }
                            }

                            PluginText {
                                visible: !root.canClipboard && root.mainObj && root.mainObj.activeLogsText !== ""
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: root.tr("err_no_clipboard", "Allow clipboard permission to copy logs.")
                                textFormat: Text.PlainText
                                font.pixelSize: Math.round(root.s(10))
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            }

                            Flickable {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(root.s(180), Math.max(root.s(36), logTxt.implicitHeight + root.s(4)))
                                clip: true
                                contentWidth: width
                                contentHeight: logTxt.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                PluginText {
                                    id: logTxt
                                    width: parent.width
                                    wrapMode: Text.WrapAnywhere
                                    text: root.logsLoading
                                        ? root.tr("logs_loading", "Loading logs...")
                                        : ((root.mainObj && root.mainObj.activeLogsError !== "")
                                            ? root.mainObj.activeLogsError
                                            : ((root.mainObj && root.mainObj.activeLogsText !== "")
                                                ? root.mainObj.activeLogsText
                                                : root.tr("logs_empty", "No recent journal entries for this service.")))
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(root.s(10))
                                    color: (root.mainObj && root.mainObj.activeLogsError !== "")
                                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
