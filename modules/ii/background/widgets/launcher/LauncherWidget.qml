import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell
import qs.modules.ii.background.widgets.launcher

// Supershell's search circle (MIT), with its second door beside it: the
// launcher (Vicinae) and the clipboard history, two 48 glass circles in a
// row.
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
            glyph: "search"
            tip: Translation.tr("Search apps")
            onActivated: Vicinae.toggle()
        }
        CircleButton {
            glyph: "clipboard"
            tip: Translation.tr("Clipboard history")
            onActivated: Vicinae.launch("clipboard:history")
        }
    }
}
