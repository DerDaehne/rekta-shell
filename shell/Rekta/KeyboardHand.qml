pragma Singleton
import QtQuick

// Which hand last led the focus, for every focus ring at once (accessibility.md, "When the ring shows"; rekta.js
// ringTravels(), :5603–5680): the ring comes with the first key that moves the focus, goes with the next press of a
// pointer or a finger, and travels from one control of a group to the next. InputWatch hears both in each window; a key
// or a finger only the compositor hears, such as a global shortcut, is told by led() or pressed().
QtObject {
    id: hand

    // A key led the focus and nothing has been pressed since. Before anything is heard only a key can have moved it.
    property bool leads: true
    // A key went down since the last press: focus that moves now follows it, also when the program moves it.
    property bool keyed: false
    // A key is down and does not repeat: a ring still travelling would trail a held key.
    property bool fresh: false
    // The ring that stood last.
    property Item lastRing: null
    readonly property list<int> bareKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Meta, Qt.Key_CapsLock]
    readonly property list<int> movingKeys: [Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right, Qt.Key_Home, Qt.Key_End, Qt.Key_PageUp, Qt.Key_PageDown]
    // Keys of whichever item has the focus come here first. It stands in no window, as it outlives every one that watches.
    readonly property Item ear: Item {
        Keys.onPressed: event => {
            hand.fresh = !event.isAutoRepeat;
            hand.hear(event.key);
            event.accepted = false;
        }
        Keys.onReleased: event => {
            hand.fresh = false;
            event.accepted = false;
        }
    }

    // The ring goes from one control of a group to the next.
    signal travels(from: Item, to: Item)

    function pressed() {
        leads = false;
        keyed = false;
    }

    function led() {
        leads = true;
    }

    function hear(key: int) {
        if (bareKeys.includes(key))
            return;
        keyed = true;
        if (movingKeys.includes(key))
            leadFrom(true);
    }

    // Told before the controls hear of it, so the ring of the control left still shows; one that does not is no start.
    function focusMoved() {
        leadFrom(leads || keyed);
    }

    // The ring a key brings to a control the press had left without one stands for no frame, so none sets out from there.
    function leadFrom(leading: bool) {
        const stood = lastRing?.visible ? lastRing : null;
        leads = leading;
        lastRing = stood;
    }

    function listenTo(item: Item) {
        const heard = Array.from(item.Keys.forwardTo);
        if (!heard.includes(ear))
            item.Keys.forwardTo = [ear, ...heard];
    }

    // The group a ring travels in: the nearest ancestor that says `ringGroup`, none for the ring of the group itself.
    function groupOf(ring: Item): var {
        const isGroup = item => item?.ringGroup === true;
        if (isGroup(ring.parent))
            return null;
        let item = ring.parent;
        while (item && !isGroup(item))
            item = item.parent;
        return item;
    }

    function ringStands(ring: Item) {
        const from = lastRing;
        lastRing = ring;
        if (!fresh || !from || from === ring)
            return;
        const group = groupOf(ring);
        if (group && groupOf(from) === group)
            travels(from, ring);
    }
}
