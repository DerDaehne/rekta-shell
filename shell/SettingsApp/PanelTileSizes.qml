pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import Settings

// The group "kacheln" of the place "steuerung": one row for every tile of the side panel's grid, in the grid's order,
// also for those this machine does not show. Each row has the area's name and a select of the sizes its tile may take
// (klein or breit). A choice is written to `panelWide` at once and the open panel
// follows.
Column {
    id: sizes

    // The settings the rows show and write.
    required property Layers settings
    // Why the rows cannot be changed now, "" when they can.
    property string disabledReason: settings.faultWord
    // What a screen reader hears of each row's select.
    property string description
    readonly property var options: PanelTiles.sizes.map(size => ({
                value: size.columns,
                text: size.name
            }))

    function indexOf(area: string): int {
        const columns = PanelTiles.columnsOf(settings.value("panelWide"), area);
        return options.findIndex(option => option.value === columns);
    }

    // The rows stand as far apart as the fields of every other group.
    spacing: Tokens.spaceM

    Repeater {
        model: PanelTiles.areas

        delegate: Item {
            id: row

            required property var modelData

            objectName: `tile-${modelData.key}`
            width: sizes.width
            height: Tokens.controlHeight

            Body {
                objectName: "name"
                anchors.verticalCenter: parent.verticalCenter
                font.weight: Tokens.fontWeightSemibold
                text: row.modelData.name
            }

            Select {
                id: select

                objectName: "size"
                x: row.width - width
                width: Geometry.inputPadding + widest.implicitWidth + Geometry.selectPaddingEnd
                label: `größe von ${row.modelData.name}`
                description: sizes.description
                disabledReason: sizes.disabledReason
                whyElsewhere: true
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
}
