pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// A deeper level inside an area's level, such as the list of all networks: it stands in place of the level's rows while it is open. It starts with a back row,
// "zurück · name", then the MenuItems declared in it, rows of a menu (states.md, "Floating surfaces"). The back row,
// Escape and ← go back, and the focus goes back to the control that opened it. Pressing a row says so in `activated`
// and the level stays open.
Column {
    id: level

    property string name
    property bool open: false
    // What opened it; the focus goes back there.
    property Item opener

    signal activated(MenuItem row)

    function show(from: Item) {
        opener = from;
        open = true;
        (rows()[0] ?? back).forceActiveFocus(Qt.TabFocusReason);
    }

    function leave() {
        if (!open)
            return;
        const held = [back, ...rows()].some(row => row.activeFocus);
        open = false;
        if (held)
            opener?.forceActiveFocus(Qt.TabFocusReason);
    }

    function choose(row: Item) {
        if (!(row instanceof MenuItem) || (row as MenuItem).disabled)
            return;
        if (row === back) {
            leave();
            return;
        }
        activated(row as MenuItem);
    }

    // The rows below the back row.
    function rows(): list<MenuItem> {
        return Array.from(children).filter(row => row instanceof MenuItem && row !== back);
    }

    width: parent ? parent.width : 0
    visible: open
    // Gone with the panel or its facet, it is closed when it comes back.
    onVisibleChanged: {
        if (!visible)
            open = false;
    }
    Accessible.role: Accessible.List
    Accessible.name: name

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Escape:
        case Qt.Key_Left:
            leave();
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            // A held key chooses once.
            if (!event.isAutoRepeat)
                choose(Window.activeFocusItem);
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    // `.rk-in-back { padding: 0 }` (rekta.css:1166–1170): at the edge.
    MenuItem {
        id: back

        objectName: "back"
        isBack: true
        inset: 0
        text: `zurück · ${level.name}`
        activeFocusOnTab: true
    }

    TapHandler {
        // A slow click is still a click.
        longPressThreshold: 0

        onTapped: eventPoint => level.choose(level.childAt(eventPoint.position.x, eventPoint.position.y))
    }
}
