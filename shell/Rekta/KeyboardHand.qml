pragma Singleton
import QtQuick

// Which hand last led the focus, for every focus ring at once (accessibility.md, "When the ring shows"; rekta.js
// ringTravels(), :5120–5127): the ring comes with the first key that moves the focus and goes with the next press of a
// pointer or a finger. InputWatch hears both in each window; a key or a finger only the compositor hears, such as a
// global shortcut, is told by led() or pressed().
QtObject {
    id: hand

    // A key led the focus and nothing has been pressed since. Before anything is heard only a key can have moved it.
    property bool leads: true
    // A key went down since the last press: focus that moves now follows it, also when the program moves it.
    property bool keyed: false
    readonly property list<int> bareKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Meta, Qt.Key_CapsLock]
    readonly property list<int> movingKeys: [Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right, Qt.Key_Home, Qt.Key_End, Qt.Key_PageUp, Qt.Key_PageDown]
    // Keys of whichever item has the focus come here first. It stands in no window, as it outlives every one that watches.
    readonly property Item ear: Item {
        Keys.onPressed: event => {
            hand.hear(event.key);
            event.accepted = false;
        }
    }

    function pressed() {
        leads = false;
        keyed = false;
    }

    function led() {
        leads = true;
        keyed = true;
    }

    function hear(key: int) {
        if (bareKeys.includes(key))
            return;
        keyed = true;
        if (movingKeys.includes(key))
            leads = true;
    }

    function focusMoved() {
        if (keyed)
            leads = true;
    }

    // Whether focus that arrives now came by key: an item hears of its focus before its window does.
    function brings(): bool {
        return leads || keyed;
    }

    function listenTo(item: Item) {
        const heard = Array.from(item.Keys.forwardTo);
        if (!heard.includes(ear))
            item.Keys.forwardTo = [ear, ...heard];
    }
}
