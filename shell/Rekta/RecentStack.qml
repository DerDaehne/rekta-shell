pragma ComponentBehavior: Bound

import QtQuick
import "Reveal.js" as Reveal

// Rekta's recent stack (navigation.md:589–617; rekta.css:171–178): the running items, the last used first, as preview
// tiles side by side over the sheet's shading, a modal surface. Each tile is four units wide and two high (a column of
// two units and space-s, spanned twice), the row centred while it fits and scrolled to keep the focus in view with
// space-xl clear, as a panorama does. ← → move the focus and stay at the ends, as in any grid (rekta.js:3685 grid()); Home
// and End go to the ends (rekta.js:3686; navigation.md:595–596). Enter, a press or the host's own choosing key brings an item to the front,
// and a click on the shading closes it (site.js:1282–1285); one on the row between the tiles does nothing. It and its
// shading fade in over duration-short; nothing in it builds in or turns. ponytail: Rekta's fade in over duration-moderate on
// ease-landing (rekta.css:176–177); take it.
// ponytail: letters (type-ahead by title, behaviour.md:405) are not handled: KWin ends the stack when the calling key is
// let go, so a letter always comes with that key held; until Rekta says whether a grid's keys act while the calling key
// is held, letters stay unhandled.
Item {
    id: stack

    // The items, each with `caption`, `icon` and `windowId`, as KWin's window switcher names them.
    property var model
    // The item with the focus; the host sets it and follows it.
    property int currentIndex: 0
    // Draws an item's preview on its tile (PreviewTile.preview); null for none.
    property Component preview: null
    // Draws an item's icon in its tile's foot (PreviewTile.iconPicture); null for a picture of the icon's URL.
    property Component iconPicture: null
    // Runs from 0 to 1 as it comes in; it leaves at once.
    property real entry: 1
    // Set by a host that has KWin blur what lies behind and shows its whole surface by surfaceOpacity: as for a sheet,
    // shading and tiles then show by entry, and KWin's blur, which goes with the square of the surface's opacity, too.
    property bool surfaceFades: false
    readonly property real surfaceOpacity: surfaceFades ? Math.sqrt(entry) : 1
    readonly property real tileWidth: 4 * Tokens.tileUnit + 3 * Tokens.spaceS
    readonly property real tileHeight: 2 * Tokens.tileUnit
    readonly property int count: tiles.count

    // The item at `index` is chosen: bring it to the front.
    signal chosen(int index)
    // A click on the shading: close it, and nothing changes.
    signal dismissed

    // Comes in with the focus where the host has put it.
    function appear() {
        comingIn.restart();
        row.contentX = 0;
        focusCurrent();
    }

    // The tile of the item whose `windowId` is `window`, or -1.
    function indexOf(window: var): int {
        for (let index = 0; index < tiles.count; index++) {
            if (String((tiles.itemAt(index) as PreviewTile).window) === String(window))
                return index;
        }
        return -1;
    }

    function step(by: int) {
        currentIndex = Math.max(0, Math.min(tiles.count - 1, currentIndex + by));
    }

    function focusCurrent() {
        const tile = tiles.itemAt(currentIndex);
        if (!tile)
            return;
        tile.forceActiveFocus();
        if (row.leftMargin > 0)
            row.contentX = -row.leftMargin;
        else
            Reveal.alongInto(row, tile, Tokens.spaceXl, row.contentWidth - row.width);
    }

    onCurrentIndexChanged: focusCurrent()
    opacity: surfaceFades ? Math.sqrt(entry) : entry
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Home && event.key !== Qt.Key_End)
            return;
        currentIndex = event.key === Qt.Key_Home ? 0 : Math.max(0, tiles.count - 1);
        event.accepted = true;
    }

    NumberAnimation {
        id: comingIn

        objectName: "comingIn"
        target: stack
        property: "entry"
        from: 0
        to: 1
        duration: Tokens.durationShort
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeIn
    }

    Rectangle {
        objectName: "shading"
        anchors.fill: parent
        color: Tokens.color.shading

        MouseArea {
            anchors.fill: parent
            onClicked: stack.dismissed()
        }
    }

    Flickable {
        id: row

        objectName: "row"
        width: parent.width
        height: stack.tileHeight + 2 * Tokens.spaceS
        anchors.verticalCenter: parent.verticalCenter
        contentWidth: tileRow.width
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        // `justify-content: safe center`: in the middle while it fits, from its leading edge once it does not.
        leftMargin: Math.max(0, (width - tileRow.width) / 2)

        Row {
            id: tileRow

            objectName: "tiles"

            padding: Tokens.spaceS
            leftPadding: Tokens.spaceXl
            rightPadding: Tokens.spaceXl
            spacing: Tokens.spaceS

            Repeater {
                id: tiles

                model: stack.model

                PreviewTile {
                    id: tile

                    required property int index
                    required property var model

                    width: stack.tileWidth
                    height: stack.tileHeight
                    columns: 4
                    rows: 2
                    title: model.caption ?? ""
                    icon: model.icon ?? ""
                    window: model.windowId ?? null
                    preview: stack.preview
                    iconPicture: stack.iconPicture
                    onActivated: stack.chosen(index)
                    onActiveFocusChanged: {
                        if (activeFocus)
                            stack.currentIndex = index;
                    }
                }
            }
        }
    }
}
