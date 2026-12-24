pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// A window on the stage's screen: a program's title and what it holds, in the shell's colours and density. It glides to
// a new box (motion.md, "Resize and re-flow"); without one it is not there.
Rectangle {
    id: window

    required property int index
    required property var box
    property bool present: true
    property real hairline: Geometry.hairline
    readonly property var content: [
        { title: "norwegen im winter", lines: 4 },
        { title: "einkauf", rows: ["brot", "kaffee", "äpfel", "zitronen", "reis", "milch", "honig", "tee"] },
        { title: "wetter", lines: 1 },
        { title: "musik", lines: 1 }
    ][index]
    // The last box it had, where it stays while it fades out.
    property var stood: box
    readonly property real inner: width - 2 * Tokens.spaceM

    onBoxChanged: if (box)
        stood = box
    x: stood?.x ?? 0
    y: stood?.y ?? 0
    width: stood?.width ?? 0
    height: stood?.height ?? 0
    color: Tokens.color.bg
    // Not rounded to a whole px of the full size, which would be less than one of the small.
    border.pixelAligned: false
    border.width: hairline
    border.color: Tokens.color.textContrastLow
    opacity: present ? 1 : 0
    visible: opacity > 0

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
    Behavior on opacity {
        NumberAnimation {
            duration: window.present ? Tokens.durationShort : Tokens.durationQuick
            easing.type: Easing.Bezier
            easing.bezierCurve: window.present ? Tokens.easeLanding : Tokens.easeOut
        }
    }

    // Clips what it holds, not its own edge.
    Item {
        anchors.fill: parent
        clip: true

        Title {
            id: title

            x: Tokens.spaceM
            y: Tokens.spaceM
            width: window.inner
            // Its size stays while the window's width glides.
            placeWidth: 0
            font.pixelSize: window.index === 0 ? Tokens.fontSizeTitle.min : Tokens.fontSizeGroup.min
            font.weight: Tokens.fontWeightLight
            maximumLineCount: 1
            text: window.content.title
        }

        Column {
            id: rows

            y: title.y + title.height + Tokens.spaceM
            width: window.width

            Repeater {
                model: window.content.rows ?? []

                delegate: Rectangle {
                    id: row

                    required property string modelData
                    required property int index
                    readonly property bool chosen: index === 0

                    objectName: `row-${index}`
                    x: window.hairline
                    width: window.width - 2 * window.hairline
                    height: Tokens.controlHeight
                    // A row the window would cut is left out. The column keeps its place, so it returns where it was.
                    opacity: rows.y + y + height <= window.height ? 1 : 0
                    color: chosen ? Tokens.color.accent : Tokens.color.bg

                    Behavior on height {
                        Glide {}
                    }

                    Body {
                        x: Tokens.spaceM
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData
                        color: row.chosen ? Tokens.color.textOnAccent : Tokens.color.textPrimary
                    }
                }
            }
        }

        Column {
            x: Tokens.spaceM
            y: title.y + title.height + Tokens.spaceM
            width: window.inner
            spacing: Tokens.spaceM
            visible: window.content.lines !== undefined

            Rectangle {
                width: parent.width
                height: Tokens.tileUnit / 2
                color: Tokens.color.contentSteel
            }

            Repeater {
                model: window.content.lines ?? 0

                delegate: Rectangle {
                    required property int index

                    width: window.inner * (index % 3 === 1 ? 0.6 : 1)
                    height: Tokens.spaceS
                    color: Tokens.color.surface
                }
            }
        }
    }
}
