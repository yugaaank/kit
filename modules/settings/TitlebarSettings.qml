pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

Group {
    id: root
    title: "Window titlebars"
    visible: source.startsWith("-- Kit Settings updates only the local values below.")
    note: error || "Apps that draw their own titlebars keep them. Fullscreen windows always hide the titlebar."

    property string source: ""
    property string error: ""
    readonly property var defaults: ({
        enabled: true, glass: false, height: 28, title: true,
        icon_size: 16, floating: true, tiled: false, maximized: false
    })

    function setting(key) {
        const value = source.match(new RegExp("^local " + key + " = (true|false|[0-9]+)$", "m"))?.[1];
        if (value === undefined)
            return defaults[key];
        return value === "true" ? true : value === "false" ? false : Number(value);
    }

    // Only replace Kit's literal assignments. Leave custom Lua and app rules intact.
    function save(changes) {
        let next = source;
        for (const key of Object.keys(changes)) {
            const line = new RegExp("^local " + key + " = (true|false|[0-9]+)$", "m");
            if (!line.test(next)) {
                error = "This option is managed in kit-titlebar.lua.";
                return;
            }
            next = next.replace(line, "local " + key + " = " + changes[key]);
        }
        if (next === source)
            return;
        error = "";
        source = next;
        file.setText(next);
    }

    FileView {
        id: file
        path: FileUtils.trimFileProtocol(Directories.config + "/eswm/kit-titlebar.lua")
        watchChanges: true
        printErrors: false
        atomicWrites: true
        onFileChanged: reload()
        onLoaded: root.source = text()
        onSaved: refresh.restart()
        onSaveFailed: {
            root.error = "Couldn’t save titlebar settings.";
            reload();
        }
    }
    Timer {
        id: refresh
        interval: 250
        onTriggered: apply.running = true
    }
    Process {
        id: apply
        command: ["esctl", "reload"]
        onExited: code => {
            if (code !== 0)
                root.error = "Settings saved. eswm couldn’t reload the configuration.";
        }
    }

    SwitchRow {
        label: "Show titlebars"
        checked: root.setting("enabled")
        onToggled: value => root.save({enabled: value})
    }
    Rectangle {
        visible: root.setting("enabled")
        Layout.fillWidth: true
        Layout.leftMargin: Tacit.space.l
        Layout.rightMargin: Tacit.space.l
        Layout.topMargin: Tacit.space.s
        Layout.bottomMargin: Tacit.space.s
        implicitHeight: root.setting("height")
        radius: Tacit.radius.row
        color: root.setting("glass") ? Appearance.colors.colPanelFrost : Tacit.raised
        MaterialSymbol {
            anchors.left: parent.left
            anchors.leftMargin: Tacit.space.s
            anchors.verticalCenter: parent.verticalCenter
            visible: root.setting("icon_size") > 0
            iconSize: root.setting("icon_size")
            text: "terminal"
            color: Tacit.inkMain
        }
        StyledText {
            anchors.centerIn: parent
            visible: root.setting("title")
            text: "Terminal"
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Tacit.inkMain
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: Tacit.space.s
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tacit.space.m
            Repeater {
                model: ["remove", "crop_square", "close"]
                MaterialSymbol {
                    required property string modelData
                    text: modelData
                    iconSize: Tacit.space.m
                    color: Tacit.inkMain
                }
            }
        }
    }
    StepperRow {
        visible: root.setting("enabled")
        label: "Height"
        value: root.setting("height")
        from: 20
        to: 64
        suffix: " px"
        onMoved: value => root.save({height: value})
    }
    Repeater {
        model: [
            {key: "glass", label: "Glass", detail: "Blur the background behind the titlebar"},
            {key: "title", label: "Window title"},
            {key: "icon_size", label: "App icon"},
            {key: "floating", label: "Floating windows"},
            {key: "tiled", label: "Tiled windows"},
            {key: "maximized", label: "Maximized windows"}
        ]
        SwitchRow {
            required property var modelData
            visible: root.setting("enabled")
            label: modelData.label
            description: modelData.detail ?? ""
            checked: !!root.setting(modelData.key)
            onToggled: value => root.save({[modelData.key]: modelData.key === "icon_size" ? (value ? 16 : 0) : value})
        }
    }
    SettingRow {
        label: "Reset titlebar settings"
        onActivated: root.save(root.defaults)
    }
}
