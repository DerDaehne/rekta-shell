pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import Settings

// The group "kacheln" of the place "steuerung": one row for every tile of the side panel's grid, in the grid's order,
// also for those this machine does not show. Each row has the area's name and a select of the sizes its tile may take
// (klein or breit), on a hairline like the pinned apps'. A choice is written to `panelWide` at once and the open panel
// follows.
Column {
    id: sizes

    // The settings the rows show and write.
    required property Layers settings
    // Why the rows cannot be changed now, "" when they can.
    property string disabledReason: settings.faultWord
    readonly property var options: PanelTiles.sizes.map(size => ({
                value: size.columns,
                text: size.name
            }))

    function indexOf(area: string): int {
        const columns = PanelTiles.columnsOf(settings.value("panelWide"), area);
        return options.findIndex(option => option.value === columns);
    }

    // A hairline row holds its controls space-s from its hairlines (rekta.css:84), at least the density's row height.
    readonly property real lineHeight: Tokens.controlHeight + 2 * Tokens.spaceS

    Repeater {
        model: PanelTiles.areas

        delegate: Item {
            id: row

            required property var modelData

            objectName: `tile-${modelData.key}`
            width: sizes.width
            height: sizes.lineHeight

            Hairline {
                width: row.width
            }

            Body {
                objectName: "name"
                x: Tokens.spaceS
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.name
            }

            Select {
                id: select

                objectName: "size"
                x: row.width - width
                y: (row.height - Tokens.controlHeight) / 2
                width: Geometry.inputPadding + widest.implicitWidth + Geometry.selectPaddingEnd
                label: `größe von ${row.modelData.name}`
                disabledReason: sizes.disabledReason
                options: sizes.options
                currentIndex: sizes.indexOf(row.modelData.key)
                onActivated: index => {
                    PanelTiles.write(sizes.settings, row.modelData.key, sizes.options[index].value);
                    currentIndex = Qt.binding(() => sizes.indexOf(row.modelData.key));
                }

                // Measured on a Text, like the one that draws the chosen option, so the width follows what is drawn.
                Text {
                    id: widest

                    visible: false
                    font.family: Tokens.fontSans
                    font.features: Typeface.features
                    font.pixelSize: Tokens.fontSizeS
                    text: sizes.options.reduce((longest, option) => option.text.length > longest.length ? option.text : longest, "")
                }
            }
        }
    }

    Hairline {
        width: sizes.width
    }
}
