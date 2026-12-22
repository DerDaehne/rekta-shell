pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// The level of an area of the panel, which the area's opener tile opens (states.md:314–390; rekta.css:1237–1252). It
// stands in the panel's `levels`, over the facet below the panel's head, on a ground of its own: as tall as the tallest
// level of the tiles that show (at most the room that shows), its top edge at its tile's, and it scrolls in itself when
// it is longer than that. Its controls stand a focus ring's reach inside its edges. It starts with the back row
// "zurück · name", then the area's rows space-m apart, without the group's heading, as in Rekta's own panel
// (site/index.html:1053–1056). It grows out of its tile and, leaving, the tile grows back out of it (motion.md,
// "Growing into a level"); the focus goes in as it opens, to its first control, and back to its tile as it leaves, at
// once (states.md:384–386): by the back row here, by Escape and ← through the panel.
// Choosing in place works inside it (states.md:293–304, :359–360): a list it opens (a PanelLevel among its `levels`)
// stands in place of its rows below its back row and slides in as the next item of a place.
Flickable {
    id: level

    property string name
    // The tile that opens it, where the focus goes back.
    property Tile tile
    property bool open: false
    // The item whose room the panel's levels share: the facet's content, which the tiles stand at the foot of.
    property Item region
    // While the second press of a double click on its tile may still come, a press on the tile's box (in the levels' room)
    // acts on nothing.
    property bool armed: false
    // Shown unseen while its height is measured.
    property bool measuring: false
    property rect armedBox: Qt.rect(0, 0, 0, 0)
    // What its content makes it, a focus ring's reach clear of both edges.
    readonly property real naturalHeight: column.height + 2 * Geometry.focusRingReach
    default property alias rows: list.data
    // Its lists chosen in place, one open at a time.
    property alias levels: chosenHolder.data
    readonly property PanelLevel chosen: Array.from(chosenHolder.children).find(child => (child as PanelLevel)?.open) ?? null
    // A fill laid over its ground and how much of its rows shows, while it grows out of its tile.
    property color fillFrom: "transparent"
    property real contentOpacity: 1

    // Opens out of its tile, from the box and the fill the tile shows (rekta.js go(), :2213–2225).
    function show() {
        const box = tile?.visible ? tile.mapToItem(parent, 0, 0, tile.width, tile.height) : Qt.rect(0, 0, 0, 0);
        const fill = tile ? Qt.tint(tile.fillColor, tile.fillFrom) : Tokens.color.bg;
        const share = growth.progress;
        stand();
        growth.start(level, box, fill, share);
    }

    // Opens as a press on its tile does: the second press of a double click on the tile then acts on nothing in it
    // (states.md:381–383).
    function showFromTile() {
        show();
        if (!tile?.visible)
            return;
        armedBox = tile.parent.mapToItem(parent, tile.x, tile.y, tile.width, tile.height);
        armed = true;
        armedFor.restart();
    }

    // Opens standing, as it does while the panel comes in with it.
    function stand() {
        growth.complete();
        armed = false;
        placeInRoom();
        open = true;
        contentY = 0;
        focusFirst();
    }

    // Gone at once, and its tile grows back from the box and the fill it shows (rekta.js out(), :2226–2234).
    function leave() {
        if (!open)
            return;
        const box = tile ? mapToItem(tile.parent, 0, 0, width, height) : Qt.rect(0, 0, 0, 0);
        const fill = Qt.tint(Tokens.color.bg, fillFrom);
        const share = growth.progress;
        growth.complete();
        open = false;
        if (!tile)
            return;
        tile.forceActiveFocus(Qt.TabFocusReason);
        growth.start(tile, box, fill, share);
    }

    // Gone at once with its tile at rest, as the panel goes or its facet changes.
    function close() {
        growth.complete();
        open = false;
    }

    // The part of the region that shows, measured from the top of the levels' room: the room less what lies beyond the
    // region (rekta.js visibleRoom(), :2192–2201).
    function visibleRoom(): var {
        const own = region.mapToItem(parent, 0, 0, region.width, region.height);
        return {
            top: Math.max(0, own.y),
            bottom: Math.min(parent.height, own.y + own.height)
        };
    }

    // What its content makes it now. A level that is closed is shown unseen for the measure (rekta.js natural(),
    // :2184–2190): a positioner out of sight misses a row that comes or goes by its `visible`, and lays itself out at the
    // next frame.
    function measure(): real {
        measuring = !open;
        layOutNow();
        const height = naturalHeight;
        measuring = false;
        return height;
    }

    // The tallest level of the panel among those whose tile shows, this one always.
    function tallestNaturalHeight(): real {
        const levels = Array.from(parent.children).map(child => child as AreaLevel);
        const others = levels.filter(other => other && other !== level && other.tile?.visible);
        return Math.max(measure(), ...others.map(other => other.measure()));
    }

    // Measured as the level opens, as rekta.js placeLevel() (:2204–2212) does, and kept while it stands: the height all
    // the panel's levels share, at most the room that shows; its top edge at its tile's, moved up only as far as it needs
    // to end at the room's foot; as wide as the region.
    function placeInRoom() {
        const room = visibleRoom();
        const own = region.mapToItem(parent, 0, 0);
        const tileTop = tile?.visible ? tile.parent.mapToItem(parent, 0, tile.y).y : room.top;
        const tall = Math.min(Math.max(0, room.bottom - room.top), tallestNaturalHeight());
        x = own.x;
        height = tall;
        y = Math.max(room.top, Math.min(tileTop, room.bottom - tall));
    }

    // Whether one of its edges runs across `item`, which then shows only in part.
    function cuts(item: Item): bool {
        const top = item.mapToItem(parent, 0, 0).y;
        const bottom = top + item.height;
        return [y, y + height].some(edge => edge > top + 0.5 && edge < bottom - 0.5);
    }

    // Its first control after the back row, else the back row (rekta.js:2172).
    function focusFirst() {
        const first = back.nextItemInFocusChain(true);
        (first && isMine(first) ? first : back).forceActiveFocus(Qt.TabFocusReason);
    }

    function isMine(item: Item): bool {
        for (let inside = item; inside; inside = inside.parent) {
            if (inside === level)
                return true;
        }
        return false;
    }

    // Places its rows now rather than at the next frame, so a change can be measured where it lands: every positioner
    // in it, the innermost first, as an inner one's height is what the outer one needs.
    function layOutNow() {
        layOutBelow(column);
    }

    function layOutBelow(item: var) {
        item.children.forEach(child => layOutBelow(child));
        if (typeof item.forceLayout === "function")
            item.forceLayout();
    }

    width: region?.width ?? 0
    visible: open || measuring
    contentWidth: width
    contentHeight: naturalHeight
    interactive: contentHeight > height
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    onContentYChanged: Tips.hide()
    Accessible.role: Accessible.Pane
    Accessible.name: name

    Keys.onPressed: event => {
        const backKey = event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space;
        if (!backKey || !back.activeFocus)
            return;
        event.accepted = true;
        // A held key goes back once.
        if (!event.isAutoRepeat)
            leave();
    }

    // It, or its tile on the way back; one at a time.
    property Grow growth: Grow {
        objectName: "growth"
    }

    // Its own ground (`.rk-levels > * { background-color: bg }`, rekta.css:1244), which does not scroll: what it covers
    // shows beside it while it grows.
    Rectangle {
        objectName: "ground"
        parent: level
        z: -1
        anchors.fill: parent
        color: Qt.tint(Tokens.color.bg, level.fillFrom)
    }

    // The second press of a double click on its tile acts on nothing in it: a press arriving within the double-click
    // interval of the one that opened it (states.md, "A double click"; rekta.js:2237–2243).
    Timer {
        id: armedFor

        interval: Application.styleHints.mouseDoubleClickInterval
        onTriggered: level.armed = false
    }

    Item {
        objectName: "armedGuard"
        parent: level
        z: 1
        x: level.armedBox.x - level.x
        y: level.armedBox.y - level.y
        width: level.armedBox.width
        height: level.armedBox.height
        enabled: level.armed

        TapHandler {
            gesturePolicy: TapHandler.WithinBounds
            acceptedButtons: Qt.AllButtons
        }
    }

    // The room it was measured for changed (the window's size arrives, a screen comes or goes).
    Connections {
        function onHeightChanged() {
            if (level.open)
                Qt.callLater(level.placeInRoom);
        }

        target: level.parent
    }

    // A focus ring's reach inside the level's edges, which clip (rekta.css:1245–1248).
    Column {
        id: column

        objectName: "content"
        x: Geometry.focusRingReach
        y: Geometry.focusRingReach
        width: level.width - 2 * Geometry.focusRingReach
        spacing: Tokens.spaceM
        opacity: level.contentOpacity

        // `.rk-in-back { padding: 0 }` (rekta.css:1231–1235): at the rows' edge.
        MenuItem {
            id: back

            objectName: "back"
            isBack: true
            inset: 0
            text: `zurück · ${level.name}`
            activeFocusOnTab: true
        }

        Facets {
            objectName: "parts"
            width: column.width
            height: level.chosen?.implicitHeight ?? list.implicitHeight
            currentIndex: level.chosen ? 1 : 0

            Column {
                id: list

                objectName: "rows"
                width: parent.width
                spacing: Tokens.spaceM
            }

            Item {
                id: chosenHolder

                width: parent.width
                height: level.chosen?.implicitHeight ?? 0
            }
        }

        TapHandler {
            // A slow click is still a click.
            longPressThreshold: 0

            onTapped: eventPoint => {
                if (column.childAt(eventPoint.position.x, eventPoint.position.y) === back)
                    level.leave();
            }
        }
    }
}
