import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// Workspace dots in a glass pill (supershell's WorkspacePill, MIT): active
// = white elongated pill, occupied = grey. Click a dot to switch. The
// shown set is the bar's own — occupied, plus the active — on the screen
// this widget sits on.
AbstractBackgroundWidget {
    id: root
    configEntryName: "workspaces"
    hoverEnabled: true

    // the screen this instance was placed on (Background.qml passes it)
    property string screenName: ""

    implicitWidth: pill.implicitWidth
    implicitHeight: 48

    readonly property var shownWorkspaces: {
        const activeId = WM.activeWorkspaceForMonitor(root.screenName)?.id ?? -1;
        return WM.workspaces
            .filter(ws => ws.id === activeId || WM.windowList.some(w => w.workspaceId === ws.id))
            .sort((a, b) => a.id - b.id);
    }
    readonly property int activeId: WM.activeWorkspaceForMonitor(root.screenName)?.id ?? -1

    GlassTile {
        desktopWidget: root
        id: pill
        anchors.centerIn: parent
        radius: height / 2
        small: true
        implicitWidth: dots.implicitWidth + 40
        implicitHeight: 48
        width: implicitWidth
        height: implicitHeight
        Behavior on width { NumberAnimation { duration: SuperTheme.motionBase; easing.type: Easing.OutCubic } }

        Row {
            id: dots
            anchors.centerIn: parent
            spacing: 10

            Repeater {
                model: root.shownWorkspaces

                WorkspaceDot {
                    id: dot
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    dotState: modelData.id === root.activeId ? "active" : "occupied"

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WM.switchWorkspace(dot.modelData.id)
                    }
                }
            }
        }
    }
}
