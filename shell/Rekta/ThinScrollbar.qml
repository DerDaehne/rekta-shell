pragma ComponentBehavior: Bound

import QtQuick

// Rekta's thin scrollbar (layout.md, "The thin scrollbar"): only the grip, no track, no arrows, square, as long as the
// content overflows and never faded. It stands over the trailing edge of `view`'s box and is as wide as the room the
// host keeps free for it; its height is the view's.
// ponytail: the grip stands flush at the trailing edge of the space-s a section keeps clear (rekta.css:1555), 2 px from the
// content, where Rekta puts a gutter of 10 px beside that padding with the grip 2 px inside; widen the section by the
// gutter while it overflows to follow it (the tile grids and the panorama's gaps are sized to the section's width).
Item {
    id: bar

    objectName: "scrollbar"

    required property Flickable view
    readonly property real range: view.contentHeight - view.height
    // One pixel of overflow is not scrolled to, as the panorama's wheel counts it.
    readonly property bool overflowing: range > 1
    readonly property real gripLength: Math.min(view.height, Math.max(Tokens.scrollbarGripMin, view.height * view.height / view.contentHeight))
    readonly property real travel: view.height - gripLength
    readonly property real gripY: travel * Math.max(0, Math.min(1, (view.contentY - view.originY) / range))
    readonly property bool lit: pointer.containsMouse || pointer.pressed

    // A child of the Flickable itself, not of its content: a wheel over the bar still finds the Flickable above it.
    parent: view
    x: view.width - width
    width: Tokens.spaceS
    height: view.height

    Loader {
        // A native scrollbar is no part of a place's turn: it stands still while the tiles turn.
        property bool turnsWhole: false

        anchors.fill: parent
        active: bar.overflowing

        // The Loader sizes a loaded Rectangle itself, so the grip stands in an Item.
        sourceComponent: Item {
            Rectangle {
                objectName: "grip"

                property bool turnsWhole: false

                x: bar.width - width
                y: bar.gripY
                width: Tokens.scrollbarThickness
                height: bar.gripLength
                color: bar.lit ? Tokens.color.textContrastMedium : Tokens.color.textContrastLow
            }
        }
    }

    MouseArea {
        id: pointer

        property real pressedAt: 0
        property real scrolledFrom: 0

        y: bar.gripY
        width: bar.width
        height: bar.gripLength
        enabled: bar.overflowing
        hoverEnabled: true
        preventStealing: true

        function sceneY(mouse: var): real {
            return mapToItem(null, mouse.x, mouse.y).y;
        }

        onPressed: mouse => {
            bar.view.cancelFlick();
            pressedAt = sceneY(mouse);
            scrolledFrom = bar.view.contentY;
        }
        onPositionChanged: mouse => {
            if (!pressed || bar.travel <= 0)
                return;
            const to = scrolledFrom + (sceneY(mouse) - pressedAt) * bar.range / bar.travel;
            bar.view.contentY = Math.max(bar.view.originY, Math.min(bar.view.originY + bar.range, to));
        }
    }
}
