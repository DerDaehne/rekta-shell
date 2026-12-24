import QtQuick
import Rekta

// The Start on the stage's screen: its title, what is pinned and the files used last, coming in waves as the Start's
// sections do. What is typed takes the title's place, as a search does.
Item {
    id: start

    required property bool here
    required property var pins
    required property bool recent
    required property string typed
    required property real placeWidth
    signal gone

    readonly property real columnsWidth: 4 * Tokens.tileUnit + 3 * Tokens.spaceS
    readonly property real sectionsTop: title.y + title.height + Tokens.spaceL

    StagePart {
        id: title

        here: start.here
        x: Tokens.spaceXl
        y: Tokens.spaceM
        width: start.width - 2 * x
        height: word.height
        onGone: start.gone()

        NavTitle {
            id: word

            objectName: "typedWord"
            placeWidth: start.placeWidth
            text: start.typed === "" ? "start" : start.typed
        }
        NavTitle {
            objectName: "searching"
            x: word.width + Tokens.spaceL
            anchors.baseline: word.baseline
            visible: start.typed !== ""
            active: false
            onGlass: true
            placeWidth: start.placeWidth
            text: "suche"
        }
    }

    StagePart {
        objectName: "sections"
        here: start.here && start.typed === ""
        x: Tokens.spaceXl
        y: start.sectionsTop
        width: start.columnsWidth
        height: start.height - y

        GroupHeading {
            id: pinnedHeading

            placeWidth: start.placeWidth
            text: "angeheftet"
        }

        // More rows than the screen holds shrink into sight, where the Start scrolls.
        StageTiles {
            id: tiles

            readonly property real room: parent.height - y - Tokens.spaceS

            objectName: "pins"
            y: pinnedHeading.height + Tokens.spaceM
            width: parent.width
            tiles: start.pins
            transformOrigin: Item.TopLeft
            scale: Math.min(1, room / Math.max(1, implicitHeight))

            Behavior on scale {
                Glide {}
            }
        }
    }

    StagePart {
        objectName: "recent"
        here: start.here && start.typed === "" && start.recent
        wave: 1
        x: 2 * Tokens.spaceXl + start.columnsWidth
        y: start.sectionsTop
        width: start.width - x - Tokens.spaceXl
        height: files.height

        Column {
            id: files

            width: parent.width
            spacing: Tokens.spaceM

            GroupHeading {
                placeWidth: start.placeWidth
                text: "zuletzt"
            }

            Repeater {
                model: ["reisekosten", "gästeliste", "notizen vom montag", "rezept für brot"]

                delegate: Body {
                    required property string modelData

                    text: modelData
                }
            }
        }
    }
}
