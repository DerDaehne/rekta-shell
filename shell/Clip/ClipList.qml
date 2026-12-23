pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import "ClipWords.js" as ClipWords

// The palette's list: the entries under the labels of their groups. A row keeps its item while its entry stands, so a
// pinned one glides to its new place; one that goes drifts off and fades, then the rest close the gap (motion.md,
// "Arriving, leaving", "Reordering"). What a row holds is built only once it comes near the view.
Scroller {
    id: list

    // The palette; untyped, as it holds the list itself.
    required property var host
    // The keys of the two groups' labels, where an entry has its ID.
    readonly property int pinnedLabel: -2
    readonly property int recentLabel: -3

    function slots(): var {
        return Array.from({ length: slotItems.count }, (_, index) => slotItems.itemAt(index));
    }

    function rowOf(key: int): Item {
        return slots().find(slot => slot.key === key && slot.visible) ?? null;
    }

    // Lays the rows out now and builds those near the view; before that all lie at the top, near by accident.
    function forceLayout() {
        column.forceLayout();
        for (const slot of slots())
            slot.build();
    }

    // Scrolls the row into view, the first one with its group's label.
    function reveal(key: int) {
        const slot = rowOf(key);
        if (!slot)
            return;
        column.forceLayout();
        elastic.rest();
        const top = key === host.shown[0] ? 0 : slot.y;
        contentY = Math.min(top, Math.max(contentY, slot.y + slot.height + column.bottomPadding - height));
    }

    // Brings the rows to these keys in this order: the new ones come in, the gone ones leave.
    function follow(keys: var) {
        for (let index = rows.count - 1; index >= 0; index--)
            letGo(index, !keys.includes(rows.get(index).key));
        let place = 0;
        for (const key of keys) {
            while (place < rows.count && rows.get(place).going)
                place++;
            bring(key, place);
            place++;
        }
    }

    function letGo(index: int, going: bool) {
        if (going && host.still)
            rows.remove(index);
        else
            rows.setProperty(index, "going", going);
    }

    function bring(key: int, place: int) {
        for (let index = place; index < rows.count; index++) {
            if (rows.get(index).key !== key)
                continue;
            if (index !== place)
                rows.move(index, place, 1);
            return;
        }
        rows.insert(place, {
            key: key,
            going: false
        });
    }

    function drop(key: int) {
        for (let index = rows.count - 1; index >= 0; index--) {
            if (rows.get(index).key === key)
                rows.remove(index);
        }
    }

    contentWidth: width
    contentHeight: column.implicitHeight
    flickableDirection: Flickable.VerticalFlick
    interactive: contentHeight > height
    clip: true
    Accessible.role: Accessible.List
    Accessible.name: "einträge"

    ListModel {
        id: rows
    }

    RowArrival {
        id: arrival
    }

    RowsMakeRoom {
        id: makeRoom
    }

    Column {
        id: column

        objectName: "rows"
        width: list.width - (bar.overflowing ? bar.width : 0)
        topPadding: Tokens.spaceXs
        bottomPadding: Tokens.spaceXs
        add: list.host.still ? null : arrival
        move: list.host.still ? null : makeRoom

        Repeater {
            id: slotItems

            model: rows

            delegate: Item {
                id: slot

                required property int key
                required property bool going
                // One row to a scroll (Elastic).
                readonly property bool turnsWhole: true
                readonly property var found: list.host.entryOf(key)
                // What it showed last, while it leaves.
                property var entry: null
                readonly property bool isLabel: key === list.pinnedLabel || key === list.recentLabel
                readonly property bool near: y + height > list.contentY - list.height && y < list.contentY + 2 * list.height
                property bool built: false
                property real leaving: 0

                width: column.width
                height: isLabel ? content.implicitHeight : list.host.entryHeight
                visible: {
                    if (going)
                        return true;
                    if (isLabel)
                        return key === list.pinnedLabel ? list.host.pinnedShown : list.host.recentShown;
                    return list.host.shown.includes(key);
                }

                onFoundChanged: {
                    if (found)
                        entry = found;
                }
                onNearChanged: Qt.callLater(list.forceLayout)
                onGoingChanged: {
                    leave.stop();
                    leaving = 0;
                    if (going)
                        leave.start();
                }
                Component.onCompleted: entry = found

                function build() {
                    if (near)
                        built = true;
                }

                NumberAnimation {
                    id: leave

                    target: slot
                    property: "leaving"
                    to: 1
                    duration: Tokens.durationQuick
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeOut
                    onFinished: list.drop(slot.key)
                }

                Loader {
                    id: content

                    x: slot.leaving * Geometry.rowLeaveDrift
                    width: slot.width
                    height: slot.isLabel ? implicitHeight : slot.height
                    opacity: 1 - slot.leaving
                    active: slot.isLabel || (slot.built && slot.entry !== null)
                    sourceComponent: slot.isLabel ? labelComponent : rowComponent
                }

                Component {
                    id: labelComponent

                    MenuLabel {
                        objectName: "label"
                        text: slot.key === list.pinnedLabel ? "angeheftet" : "zuletzt"
                        Accessible.name: text
                    }
                }

                Component {
                    id: rowComponent

                    ClipRow {
                        readonly property string time: list.host.timeOf(slot.entry)

                        objectName: "row"
                        words: slot.entry.preview
                        program: slot.entry.program
                        detail: ClipWords.detail(time, slot.entry.lines)
                        spoken: ClipWords.spoken(slot.entry, time)
                        active: slot.key === list.host.activeKey
                        pinned: slot.entry.pinned
                        pinBlocked: list.host.pinLimit
                        enabled: !slot.going

                        onPointed: at => list.host.point(slot.key, at)
                        onChosen: list.host.copy(slot.key)
                        onPinAsked: list.host.togglePin(slot.key)
                        onRemoveAsked: list.host.remove(slot.key)
                        onMenuAsked: at => list.host.openMenu(slot.key, mapToItem(list.host, at))
                    }
                }
            }
        }
    }

    ThinScrollbar {
        id: bar

        view: list
    }
}
