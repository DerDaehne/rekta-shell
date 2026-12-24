pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// A small screen that shows what the settings do. It is laid out at the size of a real one from the same tokens the shell
// takes, then drawn smaller as a whole, so every size, gap and colour on it is the shell's own.
// ponytail: glass is only see-through here, without the blur the compositor draws behind the shell's; blurred, the windows
// behind the Start are an even tint, so they fade out instead. Draw a blur (MultiEffect) should a sharp picture disturb.
Item {
    id: screen

    // The logical size: the Start's four columns with two more tile units beside them, 16 to 10.
    readonly property size wideSize: Qt.size(6 * Tokens.tileUnit + 4 * Tokens.spaceS + 3 * Tokens.spaceXl, (6 * Tokens.tileUnit + 4 * Tokens.spaceS + 3 * Tokens.spaceXl) / 1.6)
    readonly property size fullSize: tall ? Qt.size(wideSize.height, wideSize.width) : wideSize
    readonly property real ratio: fullSize.width / fullSize.height
    readonly property real shrink: width / fullSize.width
    // As wide as a hairline once drawn smaller; a thinner one would come and go with the pixels.
    readonly property real hairline: shrink > 0 ? Geometry.hairline / shrink : Geometry.hairline

    property bool tall: false
    // What stands over the ground: "windows", "start" or "panel".
    property string scene: "windows"
    // The arrangement of the windows (WindowBoxes) and the gap between them, in px of the full size.
    property string arrangement: "free"
    property real gap: 0
    property int windows: WindowBoxes.count
    // The ground, as Backdrop takes it.
    property bool solid: true
    property url picture
    property size pictureSize
    property bool pictureTurned: false
    // The tiles of the Start and of the side panel (StageTiles), and whether the Start shows the files used last.
    property var pins: []
    property var panelTiles: []
    property bool recent: true
    // What was typed in the Start, "" for nothing.
    property string typed

    readonly property real workHeight: fullSize.height - Tokens.appbarHeight
    readonly property var boxes: WindowBoxes.boxes(arrangement, fullSize.width, workHeight, gap)
    // Built when first shown and kept.
    property bool startSeen: scene === "start"
    property bool panelSeen: scene === "panel"

    implicitHeight: width / ratio
    clip: true
    onSceneChanged: {
        startSeen = startSeen || scene === "start";
        panelSeen = panelSeen || scene === "panel";
    }

    Item {
        width: screen.fullSize.width
        height: screen.fullSize.height
        scale: screen.shrink
        transformOrigin: Item.TopLeft

        Backdrop {
            objectName: "ground"
            anchors.fill: parent
            // Read only as large as the small screen shows it.
            devicePixelRatio: Screen.devicePixelRatio * screen.shrink
            solid: screen.solid
            picture: screen.picture
            pictureSize: screen.pictureSize
            pictureTurned: screen.pictureTurned
        }

        // The windows step back behind the Start (motion.md, "Step back").
        Item {
            id: desk

            readonly property bool back: screen.scene === "start"

            objectName: "windows"
            width: parent.width
            height: screen.workHeight
            scale: back ? Tokens.stepBackScale : 1
            opacity: back ? 0 : 1
            visible: opacity > 0

            Behavior on scale {
                StepBack {}
            }
            Behavior on opacity {
                StepBack {}
            }

            Repeater {
                model: WindowBoxes.count

                delegate: StageWindow {
                    objectName: `window-${index}`
                    box: screen.boxes[index] ?? null
                    hairline: screen.hairline
                    present: box !== null && index < screen.windows
                }
            }
        }

        Rectangle {
            objectName: "glass"
            anchors.fill: parent
            color: Tokens.color.glass
            opacity: desk.back ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                StepBack {}
            }
        }

        Loader {
            active: screen.startSeen
            width: parent.width
            height: screen.workHeight

            sourceComponent: StageStart {
                objectName: "start"
                here: screen.scene === "start"
                pins: screen.pins
                recent: screen.recent
                typed: screen.typed
                placeWidth: screen.fullSize.width
            }
        }

        Loader {
            active: screen.panelSeen
            anchors.right: parent.right
            height: screen.workHeight

            sourceComponent: StagePanel {
                objectName: "panel"
                here: screen.scene === "panel"
                hairline: screen.hairline
                tiles: screen.panelTiles
            }
        }

        Rectangle {
            objectName: "bar"
            y: screen.workHeight
            width: parent.width
            height: Tokens.appbarHeight
            // Over the Start's glass lies no second one.
            color: desk.back ? "transparent" : Tokens.color.glass

            BarWord {
                x: Tokens.spaceM
                text: "norwegen im winter"
            }
            BarWord {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "14:32"
                font.weight: Tokens.fontWeightSemibold
                font.features: Typeface.tabular
            }
            BarWord {
                anchors.right: parent.right
                anchors.rightMargin: Tokens.spaceM
                text: "steuerung"
            }
        }
    }

    // The edge of the screen, in its real width at every size.
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: Geometry.hairline
        border.color: Tokens.color.textContrastLow
    }

    component BarWord: Body {
        anchors.verticalCenter: parent.verticalCenter
        wrapMode: Text.NoWrap
    }

    component StepBack: NumberAnimation {
        duration: Tokens.durationModerate
        easing.type: Easing.Bezier
        easing.bezierCurve: desk.back ? Tokens.easeIn : Tokens.easeOut
    }
}
