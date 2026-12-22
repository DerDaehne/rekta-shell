pragma ComponentBehavior: Bound

import QtQuick

// Rekta's thin scrollbar (layout.md, "The thin scrollbar"): only the grip, no track, no arrows, square, as long as the
// content overflows and never faded. It stands in a gutter of its own at the trailing edge of `view`'s box, the grip
// inset in it (layout.md:52–64); its height is the view's. The host makes its content narrower by the gutter while the
// bar overflows, so nothing lies under it.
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
    // Above Elastic, which would take a press on the grip for one on a row.
    z: 1
    x: view.width - width
    width: Geometry.scrollbarGutter
    height: view.height

    Loader {
        // Without overflow the Loader holds nothing, which a place's turn counts as a part of its own (rekta.js turnsWhole()).
        property bool turnsWhole: false

        anchors.fill: parent
        active: bar.overflowing

        // The Loader sizes a loaded Rectangle itself, so the grip stands in an Item.
        sourceComponent: Item {
            Rectangle {
                objectName: "grip"

                // Like a native scrollbar, the grip stands still while the tiles turn.
                property bool turnsWhole: false

                x: bar.width - Geometry.scrollbarInset - width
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

        x: bar.width - Geometry.scrollbarInset - Tokens.scrollbarThickness
        y: bar.gripY
        width: Tokens.scrollbarThickness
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
            const from = bar.view.contentY;
            bar.view.contentY = Math.max(bar.view.originY, Math.min(bar.view.originY + bar.range, to));
            (bar.view as Scroller)?.elastic.answer(bar.view.contentY - from, 0);
        }
    }
}
