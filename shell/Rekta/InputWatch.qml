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
}
