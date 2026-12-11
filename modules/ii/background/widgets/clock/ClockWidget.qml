import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.tacit.card
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "clock"
    smallSize: 210

    implicitHeight: card.implicitHeight
    implicitWidth: card.implicitWidth

    readonly property bool forceCenter: (GlobalStates.screenLocked && Config.options.lock.centerClock)
    readonly property bool shouldShow: (!Config.options.background.widgets.clock.showOnlyWhenLocked || GlobalStates.screenLocked)
    property bool wallpaperSafetyTriggered: false
    readonly property bool lockedShown: GlobalStates.screenLocked && Config.options.lock.showLockedText
    readonly property string quoteText: Config.options.background.widgets.clock.quote.enable ? Config.options.background.widgets.clock.quote.text : ""
    // the narrow Small square fills by stacking day over date under a width-sized
    // time; the wide Medium keeps the calm sizes it always had
    readonly property bool small: root.width > 0 && root.width < 300
    readonly property real timeSize: root.small ? Math.max(52, root.width * 0.27)
        : Math.min(58, Math.max(48, root.width * 0.16))
    readonly property real clockGap: root.small ? 12 : 6
    // The card is all there is of the clock: with nothing on it (only when locked, while unlocked) the widget goes too,
    // or its empty place on the desktop kept taking right clicks, drags and the rubber band.
    visible: opacity > 0 && (root.shouldShow || root.wallpaperSafetyTriggered || root.lockedShown)
    x: forceCenter ? ((root.screenWidth - root.width) / 2) : targetX
    y: forceCenter ? ((root.screenHeight - root.height) / 2) : targetY
    visibleWhenLocked: true

    function restoreXYBinding() {
        root.x = Qt.binding(() => root.forceCenter ? ((root.screenWidth - root.width) / 2) : root.targetX);
        root.y = Qt.binding(() => root.forceCenter ? ((root.screenHeight - root.height) / 2) : root.targetY);
    }

    WidgetCard {
        id: card
        anchors.fill: parent
        configKey: "clock"
        cornerRadius: root.cornerRadius
        contentWidth: root.explicitWidth
        closable: !GlobalStates.screenLocked

        ColumnLayout {
            width: parent.width
            spacing: 0

            // the time centred, the day and date centred over or under it (Clock settings);
            // in the square Small the date stacks on two lines so the card feels filled
            TacitCaption {
                horizontalAlignment: Text.AlignHCenter
                font.weight: Font.DemiBold
                Layout.alignment: Qt.AlignHCenter
                visible: root.shouldShow && !root.small && Config.options.background.widgets.clock.datePosition === "above"
                Layout.bottomMargin: root.clockGap
                font.pixelSize: 15
                text: Qt.locale().toString(DateTime.clock.date, "dddd d MMMM")
            }
            ColumnLayout {
                visible: root.shouldShow && root.small && Config.options.background.widgets.clock.datePosition === "above"
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: root.clockGap
                spacing: 2
                TacitCaption {
                    horizontalAlignment: Text.AlignHCenter
                    font.weight: Font.DemiBold
                    Layout.alignment: Qt.AlignHCenter
                    font.pixelSize: 19
                    text: Qt.locale().toString(DateTime.clock.date, "dddd")
                }
                TacitCaption {
                    horizontalAlignment: Text.AlignHCenter
                    font.weight: Font.DemiBold
                    Layout.alignment: Qt.AlignHCenter
                    font.pixelSize: 19
                    text: Qt.locale().toString(DateTime.clock.date, "d MMMM")
                }
            }
            TacitFigure {
                visible: root.shouldShow
                Layout.alignment: Qt.AlignHCenter
                horizontalAlignment: Text.AlignHCenter
                text: DateTime.time
                font.pixelSize: root.timeSize
            }
            TacitCaption {
                horizontalAlignment: Text.AlignHCenter
                font.weight: Font.DemiBold
                Layout.alignment: Qt.AlignHCenter
                visible: root.shouldShow && !root.small && Config.options.background.widgets.clock.datePosition !== "above"
                Layout.topMargin: root.clockGap
                font.pixelSize: 15
                text: Qt.locale().toString(DateTime.clock.date, "dddd d MMMM")
            }
            ColumnLayout {
                visible: root.shouldShow && root.small && Config.options.background.widgets.clock.datePosition !== "above"
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: root.clockGap
                spacing: 2
                TacitCaption {
                    horizontalAlignment: Text.AlignHCenter
                    font.weight: Font.DemiBold
                    Layout.alignment: Qt.AlignHCenter
                    font.pixelSize: 19
                    text: Qt.locale().toString(DateTime.clock.date, "dddd")
                }
                TacitCaption {
                    horizontalAlignment: Text.AlignHCenter
                    font.weight: Font.DemiBold
                    Layout.alignment: Qt.AlignHCenter
                    font.pixelSize: 19
                    text: Qt.locale().toString(DateTime.clock.date, "d MMMM")
                }
            }
            TacitRow {
                visible: root.wallpaperSafetyTriggered
                first: !root.shouldShow
                glyph: "hide_image"
                label: Translation.tr("Wallpaper safety enforced")
            }
            TacitRow {
                visible: root.lockedShown
                first: !root.shouldShow && !root.wallpaperSafetyTriggered
                glyph: "lock"
                label: Translation.tr("Locked")
            }
            TacitRow {
                visible: root.quoteText.length > 0 && root.shouldShow
                glyph: "format_quote"
                label: root.quoteText
            }
        }
    }
}
