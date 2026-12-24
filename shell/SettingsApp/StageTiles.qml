pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// Tiles on the stage's screen, packed as TileGrid packs them: {key, name, glyph, icon, columns, rows} each. A tile that
// changes its size or place glides there, one that comes fades in, one that goes is gone (motion.md, "Glide").
TileGrid {
    id: grid

    required property var tiles
    readonly property var spans: tiles.map(tile => ({ columns: tile.columns > 2 ? across : tile.columns, rows: tile.rows }))
    readonly property var cells: packed(spans, across)

    // Brings the model to the tiles' keys and keeps the items of those that stay, so that these glide.
    function sync() {
        const keys = tiles.map(tile => tile.key);
        for (let k = shown.count - 1; k >= 0; k--) {
            if (!keys.includes(shown.get(k).key))
                shown.remove(k);
        }
        const there = Array.from({ length: shown.count }, (_, k) => shown.get(k).key);
        keys.filter(key => !there.includes(key)).forEach(key => shown.append({ key }));
    }

    placeWidth: width
    implicitHeight: span(rowsOf(spans, across), rowSize)
    onTilesChanged: sync()
    Component.onCompleted: sync()

    ListModel {
        id: shown
    }

    Repeater {
        model: shown

        delegate: Rectangle {
            id: tile

            required property string key
            readonly property int at: grid.tiles.findIndex(each => each.key === key)
            readonly property var face: grid.tiles[at]
            readonly property var cell: grid.cells[at]
            readonly property var size: grid.spans[at]

            objectName: `stage-${key}`
            x: cell ? cell.column * (grid.cellWidth + Tokens.spaceS) : 0
            y: cell ? cell.row * (grid.rowSize + Tokens.spaceS) : 0
            width: size ? grid.span(size.columns, grid.cellWidth) : 0
            height: size ? grid.span(size.rows, grid.rowSize) : 0
            radius: Tokens.radiusTile
            color: Tokens.color.surface

            Behavior on x {
                Glide {}
            }
            Behavior on y {
                Glide {}
            }
            Behavior on width {
                Glide {}
            }
            Behavior on height {
                Glide {}
            }

            NumberAnimation on opacity {
                from: 0
                to: 1
                duration: Tokens.durationShort
                easing.type: Easing.Bezier
                easing.bezierCurve: Tokens.easeLanding
            }

            Icon {
                objectName: "glyph"
                x: Geometry.tilePadding
                y: Geometry.tilePadding
                name: tile.face?.glyph ?? ""
                size: Tokens.tileIcon
            }

            PictureIcon {
                objectName: "appIcon"
                x: Geometry.tilePadding
                y: Geometry.tilePadding
                width: tile.size?.rows > 1 ? Tokens.tileIconLarge : Tokens.tileIcon
                height: width
                source: tile.face?.icon ?? ""
            }

            Body {
                x: Geometry.tilePadding
                y: tile.height - Geometry.tilePadding - height
                width: tile.width - 2 * Geometry.tilePadding
                text: tile.face?.name ?? ""
                font.pixelSize: Tokens.fontSizeXs
                font.weight: Tokens.fontWeightSemibold
                lineHeightFactor: Tokens.lineHeightCompact
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
        }
    }
}
