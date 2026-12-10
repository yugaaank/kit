import QtQuick
import QtQuick.Effects
import qs.modules.common
import Tacit.Kit as K

/**
 * One Desktop file as a grid cell (the Ambxst way): a square cell with the kind's icon
 * on top (the file's picture, else its icon-theme icon, else its glyph) and the name
 * centred below, shadowed so it reads on any wallpaper. No pill at rest; selected takes
 * the wash Files uses and the accent hairline, hover the lighter wash. Renaming turns
 * the label into the line to type in, centred in the cell. `ghost` is the place a drop
 * will land: the accent ring, saying what letting go does. The cell size is the board's
 * (DesktopTags.cell); this tag fills whatever cell it is given.
 */
Item {
    id: tag
    property string name: ""
    property string label: ""              // shown name (a launcher's Name=); name is the file's own
    property string glyph: "draft"
    property string icon: ""               // resolved icon file path (GTK theme); "" keeps the glyph
    property url picture: ""
    property bool selected: false
    property bool hovered: false
    property bool editing: false
    property bool ring: false                 // the keyboard's tag (the ring shows once a key has been pressed)
    property bool taken: false                // the typed name is already on the Desktop
    property bool ghost: false
    signal renamed(string to)
    signal editDone()
    readonly property string shown: ghost ? name : (label.length > 0 ? label : name)
    readonly property real iconSize: Tacit.size.alarm
    readonly property real pad: Tacit.space.s
    readonly property real wash: selected ? Tacit.wash.current : hovered ? Tacit.wash.hover : 0
    readonly property bool showPicture: picture.toString() !== "" && !ghost && !editing && pic.status !== Image.Error

    implicitWidth: 96
    implicitHeight: 96

    Accessible.role: Accessible.ListItem
    Accessible.name: tag.ghost ? tag.name : tag.shown + (tag.selected ? ", selected" : "")

    Rectangle {
        anchors.fill: parent
        radius: Tacit.radius.panel
        color: Qt.alpha(Tacit.inkMain, tag.wash)
        Behavior on color { ColorAnimation { duration: K.Kit.ms(Tacit.motion.hover.ms) } }
    }
    Rectangle {
        anchors.fill: parent
        radius: Tacit.radius.panel
        color: "transparent"
        border.width: tag.selected ? 1 : 0
        border.color: Qt.alpha(Tacit.accent, 0.85)
    }
    Rectangle {
        visible: tag.ghost
        anchors.fill: parent; radius: Tacit.radius.panel; color: "transparent"
        border.width: Tacit.state.focusRing; border.color: Tacit.accent
    }
    K.FocusRing { shown: tag.ring && K.Kit.focusVisible && !tag.editing; corner: Tacit.radius.panel }

    // the icon and label, shadowed as one (the source stays hidden; the effect draws it)
    Item {
        id: content
        visible: false
        anchors.fill: parent

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: tag.pad
            width: tag.width
            spacing: Tacit.space.xs

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: tag.iconSize
                height: tag.iconSize

                Image {
                    id: pic
                    visible: false
                    anchors.fill: parent
                    source: tag.ghost ? "" : tag.picture
                    sourceSize: Qt.size(2 * tag.iconSize, 2 * tag.iconSize)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                }
                Rectangle { id: thumbMask; visible: false; anchors.fill: parent; radius: Tacit.radius.art; layer.enabled: true }
                MultiEffect {
                    visible: tag.showPicture
                    anchors.fill: parent
                    source: pic; maskEnabled: true; maskSource: thumbMask
                }
                Image {
                    id: appIcon
                    anchors.fill: parent
                    visible: !tag.showPicture && !tag.ghost && tag.icon.length > 0 && status !== Image.Error && status !== Image.Null
                    source: tag.icon.length > 0 ? "file://" + tag.icon.split("/").map(encodeURIComponent).join("/") : ""
                    fillMode: Image.PreserveAspectFit
                    mipmap: true
                    asynchronous: true
                }
                K.Symbol {
                    anchors.centerIn: parent
                    visible: !tag.showPicture && !tag.ghost && (tag.icon.length === 0 || appIcon.status === Image.Error || appIcon.status === Image.Null)
                    text: tag.glyph; size: Tacit.size.headline; color: Tacit.inkMain
                }
            }
            K.TacitText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: tag.width - 2 * tag.pad
                text: tag.shown; size: "fileText"; weight: "medium"
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideRight
            }
        }
    }
    MultiEffect {
        anchors.fill: content
        source: content
        shadowEnabled: true
        shadowBlur: 0.6
        shadowColor: Qt.rgba(0, 0, 0, 0.55)
        shadowVerticalOffset: 1
        shadowHorizontalOffset: 0
    }

    Rectangle {
        visible: tag.editing
        anchors.fill: parent; radius: Tacit.radius.panel; color: Tacit.windowGround
        border.width: Tacit.state.focusRing; border.color: tag.taken ? Tacit.kit.risk : Tacit.accent
        TextInput {
            id: field
            anchors.centerIn: parent
            width: parent.width - 2 * tag.pad
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            wrapMode: TextInput.WrapAtWordBoundaryOrAnywhere
            color: Tacit.inkMain
            font.family: Tacit.font.main; font.pixelSize: Tacit.size.fileText; font.weight: Tacit.weight.medium
            persistentSelection: true; selectionColor: Tacit.accent; selectedTextColor: Tacit.inkOnAccent
            Accessible.role: Accessible.EditableText
            Accessible.name: "Name"
            onTextChanged: tag.taken = text !== tag.name && text.trim().length > 0 && tag.nameTaken(text.trim())
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (!tag.taken)
                        tag.renamed(text);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    tag.editDone();
                    event.accepted = true;
                } else {
                    event.accepted = false;
                }
            }
            onActiveFocusChanged: if (!activeFocus && tag.editing) tag.editDone()
            Connections {
                target: tag
                function onEditingChanged() {
                    if (!tag.editing) return;
                    field.text = tag.name;
                    field.forceActiveFocus();
                    const dot = tag.name.lastIndexOf(".");
                    field.select(0, dot > 0 && tag.glyph !== "folder" ? dot : tag.name.length);
                }
            }
        }
    }
    property var nameTaken: name => false
}
