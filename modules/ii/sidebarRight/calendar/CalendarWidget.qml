import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "calendar_layout.js" as CalendarLayout
import QtQuick
import QtQuick.Layouts

Item {
    id: calendar
    property int monthShift: 0
    // The week strip: an optional one-row calendar (the current week alone) with an
    // expand button in the header that unfolds the full month. Off by default, so the
    // users that want the month straight away (Background) see it unchanged.
    property bool expandable: false
    property bool expanded: false
    // A new Date() inside the layout helpers is not a QML dependency, so the grid has to be
    // bound to the clock to survive midnight. Midnight of the clock's day, not the clock
    // itself: the grid depends on the day, not on every tick.
    readonly property date today: {
        const d = DateTime.clock.date;
        return new Date(d.getFullYear(), d.getMonth(), d.getDate());
    }
    property var viewingDate: CalendarLayout.getDateInXMonthsTime(monthShift, today)
    // Weeks the viewed month actually spans (4-6): no trailing next-month row.
    readonly property int neededRows: {
        const first = (new Date(viewingDate.getFullYear(), viewingDate.getMonth(), 1).getDay() + 6) % 7;
        const days = CalendarLayout.getMonthDays(viewingDate.getMonth() + 1, viewingDate.getFullYear());
        return Math.ceil((first + days) / 7);
    }
    property var calendarLayout: CalendarLayout.getCalendarLayout(viewingDate, monthShift === 0)
    // The row of the grid that carries today: the week strip is that one row.
    readonly property int todayRow: {
        for (let r = 0; r < 6; r++)
            for (let c = 0; c < 7; c++)
                if (calendarLayout[r][c].today === 1)
                    return r;
        return 0;
    }
    // Day-rail geometry: header, hairline and grid share one width (the rail),
    // so the block aligns edge-to-edge instead of floating as a fixed-size blob.
    // In the notch's home sheet the rail sits on the right of a wider sheet, with
    // empty space to its left (IslandContent).
    readonly property int cellW: 44
    readonly property int cellH: 38
    implicitWidth: cellW * 7
    implicitHeight: calendarColumn.implicitHeight + Tacit.space.m * 2
    // The fold: the week strip unfolds to the month and folds back with the
    // emphasized curve; while it moves the surplus rows are clipped, so the same
    // motion reads as unfolding, not as a jump.
    clip: expandable
    // Unfolds with the notch's own extension motion (DefaultSpatial: the sheet's
    // height/spring curve), so expanding from the notch reads as the notch growing.
    // No height Behavior here: in the notch the sheet's own height animation (driven
    // by implicitHeight through IslandController.calendarHeight) is the one motion,
    // so the calendar unfolds exactly as the notch extends instead of racing ahead
    // of it. The desktop widget (expandable off) never animated either way.

    MouseArea {
        anchors.fill: parent
        onWheel: (event) => {
            if (!expandable || expanded) {
                if (event.angleDelta.y > 0) {
                    monthShift--;
                } else if (event.angleDelta.y < 0) {
                    monthShift++;
                }
            }
        }
    }

    ColumnLayout {
        id: calendarColumn
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Tacit.space.m
        width: calendar.implicitWidth
        spacing: Tacit.space.s

        // Header: the month as plain ink text (no pill), ghost icon buttons
        // at the right. Clicking the month jumps back to the current month;
        // the dot and the secondary ink mark a shifted month.
        RowLayout {
            Layout.fillWidth: true
            spacing: Tacit.space.xs

            RippleButton {
                id: monthButton
                implicitHeight: 30
                implicitWidth: monthLabel.implicitWidth + Tacit.space.s * 2
                buttonRadius: implicitHeight / 2
                colBackgroundHover: Tacit.raisedHot
                colRipple: Tacit.raisedHot
                downAction: () => calendar.monthShift = 0

                contentItem: StyledText {
                    id: monthLabel
                    text: `${calendar.monthShift != 0 ? "• " : ""}${calendar.viewingDate.toLocaleDateString(Qt.locale(), "MMMM yyyy")}`
                    font.pixelSize: Tacit.size.row
                    font.weight: Font.Medium
                    color: calendar.monthShift != 0 ? Tacit.inkSec : Tacit.inkMain
                }

                StyledToolTip {
                    text: calendar.monthShift === 0 ? "" : Translation.tr("Jump to current month")
                    extraVisibleCondition: calendar.monthShift !== 0
                }
            }
            Item {
                Layout.fillWidth: true
            }
            RippleButton {
                visible: calendar.expanded || !calendar.expandable
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: 15
                colBackgroundHover: Tacit.raisedHot
                colRipple: Tacit.raisedHot
                downAction: () => calendar.monthShift--
                contentItem: MaterialSymbol {
                    text: "chevron_left"
                    iconSize: Appearance.font.pixelSize.larger
                    horizontalAlignment: Text.AlignHCenter
                    color: Tacit.inkSec
                }
            }
            RippleButton {
                visible: calendar.expanded || !calendar.expandable
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: 15
                colBackgroundHover: Tacit.raisedHot
                colRipple: Tacit.raisedHot
                downAction: () => calendar.monthShift++
                contentItem: MaterialSymbol {
                    text: "chevron_right"
                    iconSize: Appearance.font.pixelSize.larger
                    horizontalAlignment: Text.AlignHCenter
                    color: Tacit.inkSec
                }
            }
            // The week strip's toggle: fold the month out, fold it back in.
            RippleButton {
                visible: calendar.expandable
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: 15
                colBackgroundHover: Tacit.raisedHot
                colRipple: Tacit.raisedHot
                downAction: () => {
                    calendar.monthShift = 0;
                    calendar.expanded = !calendar.expanded;
                }
                contentItem: MaterialSymbol {
                    text: calendar.expanded ? "expand_less" : "expand_more"
                    iconSize: Appearance.font.pixelSize.larger
                    horizontalAlignment: Text.AlignHCenter
                    color: Tacit.inkSec
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Tacit.hairline
        }

        // Weekday labels, one over each rail column.
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Repeater {
                model: CalendarLayout.weekDays
                delegate: Item {
                    Layout.fillWidth: true
                    implicitHeight: 18

                    StyledText {
                        anchors.fill: parent
                        text: Translation.tr(modelData.day).toUpperCase()
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Tacit.size.meta
                        font.weight: Font.Medium
                        color: Tacit.inkMeta
                    }
                }
            }
        }

        // Day rows: the whole month, or the strip's one row (the week carrying
        // today). Today is an ink capsule (paper ink on paper), not a borrowed
        // accent block; weekends step down to inkSec, and in the full month the
        // neighbouring months' days fade to inkFaint. In the strip they keep the
        // ordinary ink — the week, not the month, is the unit there.
        Repeater {
            id: calendarRows
            model: calendar.expanded || !calendar.expandable ? calendar.neededRows : 1
            delegate: RowLayout {
                readonly property int row: calendar.expanded || !calendar.expandable ? modelData : calendar.todayRow
                Layout.fillWidth: true
                spacing: 0
                Repeater {
                    model: Array(7).fill(row)
                    delegate: Item {
                        readonly property var cell: calendar.calendarLayout[modelData][index]
                        Layout.fillWidth: true
                        implicitHeight: calendar.cellH

                        Rectangle {
                            anchors.centerIn: parent
                            implicitWidth: 34
                            implicitHeight: 34
                            radius: 17
                            visible: cell.today === 1
                            color: Tacit.paper
                        }
                        StyledText {
                            anchors.centerIn: parent
                            text: cell.day
                            font.pixelSize: Tacit.size.row
                            font.weight: cell.today === 1 ? Font.DemiBold : Font.Normal
                            color: cell.today === 1 ? Tacit.paperInk
                                : cell.today === -1 && (calendar.expanded || !calendar.expandable) ? Tacit.inkFaint
                                : index >= 5 ? Tacit.inkSec : Tacit.inkMain
                        }
                    }
                }
            }
        }
    }
}
