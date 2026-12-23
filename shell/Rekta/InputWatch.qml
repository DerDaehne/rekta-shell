import QtQuick

// Hears every press and every key of its window before a control takes them (rekta.js listens while they capture): a
// press hides a tip and the focus rings, a key that moves the focus brings the ring back (KeyboardHand). Every window
// lays one over its content.
Item {
    id: watch

    readonly property Item focused: Window.activeFocusItem
    // The control that last had the focus: a window that comes back only hands it back.
    property Item lastFocus: null

    // Each press, at `at` in its parent, for a host that has more to do on it.
    signal pressed(point at)

    anchors.fill: parent
    z: Tokens.layerFloat + 1
    onFocusedChanged: {
        if (!focused || focused === lastFocus)
            return;
        lastFocus = focused;
        KeyboardHand.listenTo(focused);
        KeyboardHand.focusMoved();
    }

    PointHandler {
        acceptedButtons: Qt.AllButtons
        onActiveChanged: {
            if (!active)
                return;
            KeyboardHand.pressed();
            Tips.hide();
            watch.pressed(point.position);
        }
    }

    // The ring under way (rekta.js ringTravels(), :5139–5159), the only thing of the watch that shows: the control has
    // the focus from the first frame, this is only its picture. Both ends are read anew each frame, so it lands right when
    // the focus scrolls.
    Rectangle {
        id: traveller

        property FocusRing from: null
        property FocusRing to: null
        property real way: 0

        function start(from: FocusRing, to: FocusRing) {
            // Every window's watch hears of it.
            if (to.Window.window !== watch.Window.window)
                return;
            land();
            traveller.from = from;
            traveller.to = to;
            to.travelling = true;
            going.restart();
        }

        function land() {
            going.stop();
            if (to)
                to.travelling = false;
            from = to = null;
        }

        function follow() {
            if (!from || !to) {
                land();
                return;
            }
            const a = from.mapToItem(watch, 0, 0, from.width, from.height);
            const b = to.mapToItem(watch, 0, 0, to.width, to.height);
            const between = (start, end) => start + (end - start) * way;
            x = between(a.x, b.x);
            y = between(a.y, b.y);
            width = between(a.width, b.width);
            height = between(a.height, b.height);
        }

        objectName: "traveller"
        visible: going.running && to !== null && to.stands
        color: "transparent"
        border.width: to?.border.width ?? 0
        border.color: to?.border.color ?? "transparent"
        onWayChanged: follow()

        NumberAnimation {
            id: going

            target: traveller
            property: "way"
            from: 0
            to: 1
            duration: Tokens.durationPress
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
            onFinished: traveller.land()
        }
    }

    Connections {
        target: KeyboardHand

        function onTravels(from: Item, to: Item) {
            traveller.start(from as FocusRing, to as FocusRing);
        }
    }
}
