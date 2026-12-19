import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell
import qs.modules.ii.background.widgets.launcher

// Supershell's search circle (MIT), with its second door beside it: the
// supershell launcher (apps) and its clipboard mode, two 48 glass circles in
// a row. Both open the one launcher window (modules/ii/superLauncher) on
// their mode.
AbstractBackgroundWidget {
    id: root
    configEntryName: "launcher"
    hoverEnabled: true

    implicitWidth: 108
    implicitHeight: 48

    Row {
        anchors.centerIn: parent
        spacing: 12

        CircleButton {
            desktopWidget: root
            glyph: "search"
            tip: Translation.tr("Search apps")
            onActivated: {
                GlobalStates.searchKind = "launcher";
                GlobalStates.searchQuery = "";
                GlobalStates.searchOpen = true;
            }
        }
        CircleButton {
            desktopWidget: root
            glyph: "clipboard"
            tip: Translation.tr("Clipboard history")
            onActivated: {
                GlobalStates.searchKind = "clipboard";
                GlobalStates.searchQuery = "";
                GlobalStates.searchOpen = true;
            }
        }
    }
}
