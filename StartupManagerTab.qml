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

    // 1. Header Card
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
                    font.pixelSize: root.s(20)
                    color: root.themeObj ? root.themeObj.blue : "#89b4fa"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: root.s(2)

                PluginText {
                    Layout.fillWidth: true
                    text: root.tr("header_title", "Startup & Services")
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(15)
                    font.bold: true
                    elide: Text.ElideRight
                }

                PluginText {
                    Layout.fillWidth: true
                    text: root._summaryText()
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(12)
                    color: root.counts.servicesFailed > 0
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                    wrapMode: Text.WordWrap
                }
            }

            Rectangle {
                implicitWidth: refRow.implicitWidth + root.s(20)
                height: root.s(32)
                radius: root.cardRadius
                opacity: root.loading ? 0.6 : 1.0
                color: refMouse.containsMouse
                    ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                    : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                Row {
                    id: refRow
                    anchors.centerIn: parent
                    spacing: root.s(6)

                    PluginIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰑐"
                        font.pixelSize: root.s(14)
                        color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                    }

                    PluginText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.tr("refresh", "Refresh")
                        textFormat: Text.PlainText
                        font.pixelSize: root.s(12)
                        font.bold: true
                        color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                    }
                }

                MouseArea {
                    id: refMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.canExec && !root.loading
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.mainObj) root.mainObj.refresh()
                }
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
                font.pixelSize: root.s(16)
                color: root.themeObj ? root.themeObj.red : "#f38ba8"
            }

            PluginText {
                Layout.fillWidth: true
                text: root.errMsg
                textFormat: Text.PlainText
                font.pixelSize: root.s(12)
                color: root.themeObj ? root.themeObj.red : "#f38ba8"
                wrapMode: Text.WordWrap
            }
        }
    }

    // 2. Navigation Tabs + Search + Add Controls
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

            // Section switcher (Autostart / User Services)
            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(8)

                // Autostart tab
                Rectangle {
                    readonly property bool selected: root.section === "autostart"
                    Layout.fillWidth: true
                    height: root.s(36)
                    radius: root.cardRadius
                    color: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (tabAutoMouse.containsMouse
                            ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                            : (root.themeObj ? root.themeObj.surface1 : "#45475a"))

                    Row {
                        anchors.centerIn: parent
                        spacing: root.s(6)

                        PluginIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰀻"
                            font.pixelSize: root.s(15)
                            color: parent.parent.selected
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }

                        PluginText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.tr("sec_autostart", "Autostart Apps") + " (" + root.counts.autostartEnabled + "/" + root.counts.autostartTotal + ")"
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(12)
                            font.bold: true
                            color: parent.parent.selected
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }
                    }

                    MouseArea {
                        id: tabAutoMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.section = "autostart"
                    }
                }

                // Services tab
                Rectangle {
                    readonly property bool selected: root.section === "services"
                    Layout.fillWidth: true
                    height: root.s(36)
                    radius: root.cardRadius
                    color: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (tabSvcMouse.containsMouse
                            ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                            : (root.themeObj ? root.themeObj.surface1 : "#45475a"))

                    Row {
                        anchors.centerIn: parent
                        spacing: root.s(6)

                        PluginIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰒓"
                            font.pixelSize: root.s(15)
                            color: parent.parent.selected
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }

                        PluginText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.tr("sec_services", "User Services") + " (" + root.counts.servicesRunning + ")"
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(12)
                            font.bold: true
                            color: parent.parent.selected
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }

                        Rectangle {
                            visible: root.counts.servicesFailed > 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: root.s(8)
                            height: root.s(8)
                            radius: root.s(4)
                            color: root.themeObj ? root.themeObj.red : "#f38ba8"
                        }
                    }

                    MouseArea {
                        id: tabSvcMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.section = "services";
                            root.showAddPanel = false;
                        }
                    }
                }
            }

            // Search bar + Add button (Autostart) or Filter chips (Services)
            RowLayout {
                Layout.fillWidth: true
                spacing: root.s(8)

                Rectangle {
                    Layout.fillWidth: true
                    height: root.s(34)
                    radius: root.cardRadius
                    color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: root.s(10)
                        anchors.rightMargin: root.s(8)
                        spacing: root.s(6)

                        PluginIcon {
                            text: "󰍉"
                            font.pixelSize: root.s(14)
                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                        }

                        TextInput {
                            id: searchField
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            font.pixelSize: root.s(12)
                            color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                            selectionColor: root.themeObj ? root.themeObj.blue : "#89b4fa"
                            clip: true
                            text: root.searchQuery
                            onTextChanged: root.searchQuery = text

                            PluginText {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: searchField.text === ""
                                text: root.section === "autostart"
                                    ? root.tr("search_autostart", "Filter startup apps...")
                                    : root.tr("search_services", "Filter systemd user services...")
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(12)
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            }
                        }

                        PluginIcon {
                            visible: searchField.text !== ""
                            text: "󰅖"
                            font.pixelSize: root.s(13)
                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: searchField.text = ""
                            }
                        }
                    }
                }

                // Add Startup App button
                Rectangle {
                    visible: root.section === "autostart"
                    implicitWidth: addBtnRow.implicitWidth + root.s(20)
                    height: root.s(34)
                    radius: root.cardRadius
                    color: root.showAddPanel
                        ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                        : (root.themeObj ? root.themeObj.blue : "#89b4fa")

                    Row {
                        id: addBtnRow
                        anchors.centerIn: parent
                        spacing: root.s(5)

                        PluginIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.showAddPanel ? "󰅖" : "󰐕"
                            font.pixelSize: root.s(14)
                            color: root.showAddPanel
                                ? (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                : (root.themeObj ? root.themeObj.base : "#1e1e2e")
                        }

                        PluginText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.showAddPanel ? root.tr("close", "Close") : root.tr("add_app", "Add")
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(12)
                            font.bold: true
                            color: root.showAddPanel
                                ? (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                : (root.themeObj ? root.themeObj.base : "#1e1e2e")
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.showAddPanel = !root.showAddPanel;
                            if (root.showAddPanel && root.addMode === "apps" && root.mainObj) {
                                root.mainObj.loadInstalledApps();
                            }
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

                    Rectangle {
                        required property var modelData
                        readonly property bool selected: root.svcFilter === modelData.id
                        readonly property bool isFailWarn: modelData.id === "failed" && root.counts.servicesFailed > 0

                        Layout.fillWidth: true
                        height: root.s(28)
                        radius: root.cardRadius
                        color: selected
                            ? (isFailWarn
                                ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                                : (root.themeObj ? root.themeObj.blue : "#89b4fa"))
                            : (chipMouse.containsMouse
                                ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                                : (root.themeObj ? root.themeObj.surface1 : "#45475a"))

                        PluginText {
                            anchors.centerIn: parent
                            text: modelData.label
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(11)
                            font.bold: selected || isFailWarn
                            color: selected
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (isFailWarn
                                    ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                                    : (root.themeObj ? root.themeObj.text : "#cdd6f4"))
                        }

                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.svcFilter = modelData.id
                        }
                    }
                }
            }
        }
    }

    // 3. Collapsible Add Startup App Panel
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

                Rectangle {
                    readonly property bool selected: root.addMode === "apps"
                    Layout.fillWidth: true
                    height: root.s(30)
                    radius: root.cardRadius
                    color: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                    Row {
                        anchors.centerIn: parent
                        spacing: root.s(5)
                        PluginIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰀻"
                            font.pixelSize: root.s(13)
                            color: parent.parent.selected ? (root.themeObj ? root.themeObj.base : "#1e1e2e") : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }
                        PluginText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.tr("add_from_apps", "Installed Apps")
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(11)
                            font.bold: true
                            color: parent.parent.selected ? (root.themeObj ? root.themeObj.base : "#1e1e2e") : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.addMode = "apps";
                            if (root.mainObj) root.mainObj.loadInstalledApps();
                        }
                    }
                }

                Rectangle {
                    readonly property bool selected: root.addMode === "custom"
                    Layout.fillWidth: true
                    height: root.s(30)
                    radius: root.cardRadius
                    color: selected
                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                        : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                    Row {
                        anchors.centerIn: parent
                        spacing: root.s(5)
                        PluginIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰆍"
                            font.pixelSize: root.s(13)
                            color: parent.parent.selected ? (root.themeObj ? root.themeObj.base : "#1e1e2e") : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }
                        PluginText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.tr("add_custom_cmd", "Custom Command")
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(11)
                            font.bold: true
                            color: parent.parent.selected ? (root.themeObj ? root.themeObj.base : "#1e1e2e") : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.addMode = "custom"
                    }
                }
            }

            // Mode A: Installed Applications picker
            ColumnLayout {
                visible: root.addMode === "apps"
                Layout.fillWidth: true
                spacing: root.s(8)

                Rectangle {
                    Layout.fillWidth: true
                    height: root.s(32)
                    radius: root.cardRadius
                    color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: root.s(10)
                        anchors.rightMargin: root.s(8)
                        spacing: root.s(6)

                        PluginIcon {
                            text: "󰍉"
                            font.pixelSize: root.s(13)
                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                        }

                        TextInput {
                            id: appSearchInput
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            font.pixelSize: root.s(12)
                            color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                            clip: true
                            text: root.appSearchQuery
                            onTextChanged: root.appSearchQuery = text

                            PluginText {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: appSearchInput.text === ""
                                text: root.tr("search_installed", "Search installed applications...")
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(12)
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            }
                        }
                    }
                }

                PluginText {
                    visible: root.appsLoading
                    text: root.tr("loading_apps", "Scanning installed applications...")
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(11)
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
                                            text: modelData.name
                                            textFormat: Text.PlainText
                                            font.pixelSize: root.s(12)
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }

                                        PluginText {
                                            Layout.fillWidth: true
                                            text: modelData.comment || modelData.exec
                                            textFormat: Text.PlainText
                                            font.pixelSize: root.s(10)
                                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                            elide: Text.ElideRight
                                        }
                                    }

                                    PluginIcon {
                                        text: "󰐕"
                                        font.pixelSize: root.s(15)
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

            // Mode B: Custom Command Form
            ColumnLayout {
                visible: root.addMode === "custom"
                Layout.fillWidth: true
                spacing: root.s(8)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.s(8)

                    Rectangle {
                        Layout.fillWidth: true
                        height: root.s(34)
                        radius: root.cardRadius
                        color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                        TextInput {
                            id: customNameInput
                            anchors.fill: parent
                            anchors.leftMargin: root.s(10)
                            anchors.rightMargin: root.s(10)
                            verticalAlignment: TextInput.AlignVCenter
                            font.pixelSize: root.s(12)
                            color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                            clip: true

                            PluginText {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: customNameInput.text === ""
                                text: root.tr("custom_name_ph", "Entry name (e.g. Syncthing)")
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(12)
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: root.s(34)
                        radius: root.cardRadius
                        color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                        TextInput {
                            id: customExecInput
                            anchors.fill: parent
                            anchors.leftMargin: root.s(10)
                            anchors.rightMargin: root.s(10)
                            verticalAlignment: TextInput.AlignVCenter
                            font.pixelSize: root.s(12)
                            font.family: "monospace"
                            color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                            clip: true

                            PluginText {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: customExecInput.text === ""
                                text: root.tr("custom_exec_ph", "Command (e.g. /usr/bin/app --tray)")
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(12)
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.s(8)

                    Rectangle {
                        Layout.fillWidth: true
                        height: root.s(34)
                        radius: root.cardRadius
                        color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                        TextInput {
                            id: customCommentInput
                            anchors.fill: parent
                            anchors.leftMargin: root.s(10)
                            anchors.rightMargin: root.s(10)
                            verticalAlignment: TextInput.AlignVCenter
                            font.pixelSize: root.s(12)
                            color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                            clip: true

                            PluginText {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: customCommentInput.text === ""
                                text: root.tr("custom_desc_ph", "Optional description")
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(12)
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            }
                        }
                    }

                    Rectangle {
                        readonly property bool ready: customNameInput.text.trim() !== "" && customExecInput.text.trim() !== ""
                        implicitWidth: createTxt.implicitWidth + root.s(24)
                        height: root.s(34)
                        radius: root.cardRadius
                        color: ready
                            ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                            : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                        PluginText {
                            id: createTxt
                            anchors.centerIn: parent
                            text: root.tr("create_entry", "Add to Startup")
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(12)
                            font.bold: true
                            color: parent.ready
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: parent.ready && root.busyKey === ""
                            cursorShape: parent.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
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
    }

    // 4A. Autostart Entries List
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
                font.pixelSize: root.s(12)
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
                        spacing: root.s(2)

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.s(6)

                            PluginText {
                                Layout.maximumWidth: parent.width - srcBadge.width - root.s(10)
                                text: autoCard.modelData.name
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(13)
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
                                    font.pixelSize: root.s(10)
                                    color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                }
                            }
                        }

                        PluginText {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: autoCard.modelData.comment || autoCard.modelData.exec
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(11)
                            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                            elide: Text.ElideRight
                        }

                        PluginText {
                            Layout.fillWidth: true
                            visible: autoCard.modelData.comment !== "" && autoCard.modelData.exec !== ""
                            text: autoCard.modelData.exec
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(10)
                            font.family: "monospace"
                            color: root.themeObj ? root.themeObj.overlay1 : "#7f849c"
                            elide: Text.ElideRight
                        }
                    }

                    // Remove button (only for user-owned entries)
                    Rectangle {
                        visible: autoCard.modelData.source === "user"
                        width: root.s(30)
                        height: root.s(30)
                        radius: root.cardRadius
                        color: delAutoMouse.containsMouse
                            ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                            : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                        PluginIcon {
                            anchors.centerIn: parent
                            text: "󰩹"
                            font.pixelSize: root.s(14)
                            color: delAutoMouse.containsMouse
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.red : "#f38ba8")
                        }

                        MouseArea {
                            id: delAutoMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: root.busyKey === ""
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.mainObj) root.mainObj.removeAutostart(autoCard.modelData.id)
                        }
                    }

                    // Native-style pill switch
                    Rectangle {
                        width: root.s(42)
                        height: root.s(24)
                        radius: root.s(12)
                        color: autoCard.modelData.enabled
                            ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                            : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                        Rectangle {
                            width: root.s(18)
                            height: root.s(18)
                            radius: root.s(9)
                            anchors.verticalCenter: parent.verticalCenter
                            x: autoCard.modelData.enabled ? (parent.width - width - root.s(3)) : root.s(3)
                            color: autoCard.modelData.enabled
                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")

                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.busyKey === ""
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.mainObj) root.mainObj.toggleAutostart(autoCard.modelData.id, !autoCard.modelData.enabled)
                        }
                    }
                }
            }
        }
    }

    // 4B. Systemd User Services List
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
                font.pixelSize: root.s(12)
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
                font.pixelSize: root.s(12)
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

                        // Status indicator dot
                        Rectangle {
                            width: root.s(9)
                            height: root.s(9)
                            radius: root.s(5)
                            color: svcCard.stColor
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: root.s(2)

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: root.s(6)

                                PluginText {
                                    Layout.fillWidth: true
                                    text: svcCard.modelData.name
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(13)
                                    font.bold: true
                                    elide: Text.ElideRight
                                }

                                // Runtime state pill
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
                                        font.pixelSize: root.s(10)
                                        font.bold: svcCard.modelData.isActive || svcCard.modelData.isFailed
                                        color: svcCard.stColor
                                    }
                                }

                                // Unit file state pill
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
                                        font.pixelSize: root.s(10)
                                        color: svcCard.modelData.isEnabled
                                            ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                                            : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                                    }
                                }
                            }

                            PluginText {
                                Layout.fillWidth: true
                                visible: svcCard.modelData.description !== ""
                                text: svcCard.modelData.description
                                textFormat: Text.PlainText
                                font.pixelSize: root.s(11)
                                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Action buttons row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.s(6)

                        // Start / Stop
                        Rectangle {
                            implicitWidth: runActRow.implicitWidth + root.s(16)
                            height: root.s(26)
                            radius: root.cardRadius
                            color: runActMouse.containsMouse
                                ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                                : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                            Row {
                                id: runActRow
                                anchors.centerIn: parent
                                spacing: root.s(4)
                                PluginIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: svcCard.modelData.isActive ? "󰓛" : "󰐊"
                                    font.pixelSize: root.s(12)
                                    color: svcCard.modelData.isActive
                                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                                        : (root.themeObj ? root.themeObj.green : "#a6e3a1")
                                }
                                PluginText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: svcCard.modelData.isActive ? root.tr("act_stop", "Stop") : root.tr("act_start", "Start")
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(11)
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: runActMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: root.busyKey === ""
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.mainObj) root.mainObj.serviceAction(svcCard.modelData.unit, svcCard.modelData.isActive ? "stop" : "start")
                            }
                        }

                        // Restart
                        Rectangle {
                            implicitWidth: rstRow.implicitWidth + root.s(16)
                            height: root.s(26)
                            radius: root.cardRadius
                            color: rstMouse.containsMouse
                                ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                                : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                            Row {
                                id: rstRow
                                anchors.centerIn: parent
                                spacing: root.s(4)
                                PluginIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰜉"
                                    font.pixelSize: root.s(12)
                                    color: root.themeObj ? root.themeObj.blue : "#89b4fa"
                                }
                                PluginText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.tr("act_restart", "Restart")
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(11)
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: rstMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: root.busyKey === ""
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.mainObj) root.mainObj.serviceAction(svcCard.modelData.unit, "restart")
                            }
                        }

                        // Enable / Disable autostart
                        Rectangle {
                            visible: svcCard.modelData.canToggleEnable
                            implicitWidth: enRow.implicitWidth + root.s(16)
                            height: root.s(26)
                            radius: root.cardRadius
                            color: enMouse.containsMouse
                                ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                                : (root.themeObj ? root.themeObj.surface1 : "#45475a")

                            Row {
                                id: enRow
                                anchors.centerIn: parent
                                spacing: root.s(4)
                                PluginIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰐥"
                                    font.pixelSize: root.s(12)
                                    color: svcCard.modelData.isEnabled
                                        ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                                        : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                                }
                                PluginText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: svcCard.modelData.isEnabled
                                        ? root.tr("act_disable", "Disable")
                                        : root.tr("act_enable", "Enable")
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(11)
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: enMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: root.busyKey === ""
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.mainObj) root.mainObj.serviceAction(svcCard.modelData.unit, svcCard.modelData.isEnabled ? "disable" : "enable")
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Journal logs toggle
                        Rectangle {
                            visible: root.hasJournalctl
                            implicitWidth: logBtnRow.implicitWidth + root.s(16)
                            height: root.s(26)
                            radius: root.cardRadius
                            color: svcCard.logsOpen
                                ? (root.themeObj ? root.themeObj.blue : "#89b4fa")
                                : (logBtnMouse.containsMouse
                                    ? (root.themeObj ? root.themeObj.surface2 : "#585b70")
                                    : (root.themeObj ? root.themeObj.surface1 : "#45475a"))

                            Row {
                                id: logBtnRow
                                anchors.centerIn: parent
                                spacing: root.s(4)
                                PluginIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰈙"
                                    font.pixelSize: root.s(12)
                                    color: svcCard.logsOpen
                                        ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                }
                                PluginText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.tr("act_logs", "Logs")
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(11)
                                    font.bold: true
                                    color: svcCard.logsOpen
                                        ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                }
                            }

                            MouseArea {
                                id: logBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.mainObj) root.mainObj.toggleLogs(svcCard.modelData.unit)
                            }
                        }
                    }

                    // Expandable Journal Log Viewer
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
                                    text: "journalctl --user -u " + svcCard.modelData.unit
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(10)
                                    font.family: "monospace"
                                    color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: root.mainObj && root.mainObj.activeLogsText !== ""
                                    implicitWidth: cpRow.implicitWidth + root.s(14)
                                    height: root.s(22)
                                    radius: root.cardRadius
                                    color: root.copiedLogs
                                        ? (root.themeObj ? root.themeObj.green : "#a6e3a1")
                                        : (root.themeObj ? root.themeObj.base : "#1e1e2e")

                                    Row {
                                        id: cpRow
                                        anchors.centerIn: parent
                                        spacing: root.s(4)
                                        PluginIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.copiedLogs ? "󰄬" : "󰆏"
                                            font.pixelSize: root.s(11)
                                            color: root.copiedLogs
                                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                        }
                                        PluginText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: root.copiedLogs ? root.tr("copied", "Copied") : root.tr("copy", "Copy")
                                            textFormat: Text.PlainText
                                            font.pixelSize: root.s(10)
                                            font.bold: true
                                            color: root.copiedLogs
                                                ? (root.themeObj ? root.themeObj.base : "#1e1e2e")
                                                : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.mainObj) root.mainObj.copyText(root.mainObj.activeLogsText);
                                            root.copiedLogs = true;
                                            copiedTimer.restart();
                                        }
                                    }
                                }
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
                                        : ((root.mainObj && root.mainObj.activeLogsText !== "")
                                            ? root.mainObj.activeLogsText
                                            : root.tr("logs_empty", "No recent journal entries for this service."))
                                    textFormat: Text.PlainText
                                    font.pixelSize: root.s(10)
                                    font.family: "monospace"
                                    color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
