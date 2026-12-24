import QtQuick
import Rekta

// The side panel on the stage's screen: its title and the tiles of "steuerung".
StagePart {
    id: panel

    required property var tiles
    property real hairline: Geometry.hairline

    fromEdge: true
    arriveBy: width
    leaveBy: width
    leaveTime: Tokens.durationShort
    // As wide as the side panel (SidePanel.panelWidth).
    width: 2.5 * Tokens.tileUnit + Tokens.spaceS + 2 * Tokens.spaceM
    height: parent?.height ?? 0

    Rectangle {
        anchors.fill: parent
        color: Tokens.color.bg

        Rectangle {
            width: panel.hairline
            height: parent.height
            color: Tokens.color.textContrastLow
        }

        NavTitle {
            id: title

            x: Tokens.spaceM
            y: Tokens.spaceM
            // The facet sizes, as at the panel's width.
            font.pixelSize: Tokens.fontSizePivotActive.min
            text: "steuerung"
        }

        StageTiles {
            objectName: "panelTiles"
            x: Tokens.spaceM
            y: title.y + title.height + Tokens.spaceM
            width: parent.width - 2 * Tokens.spaceM
            height: implicitHeight
            // As low as the panel's own tiles, without their state word (OpenerTile).
            rowSize: 2 * Geometry.tilePadding + Tokens.tileIcon + Tokens.spaceXs + Tokens.fontSizeXs * Tokens.lineHeightCompact
            tiles: panel.tiles
        }
    }
}
