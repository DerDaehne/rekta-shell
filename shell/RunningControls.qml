pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// The windows used last on one screen as running things in its app bar (navigation.md, "A few running things, by last
// use", :380–424): the one used last first, each its program's picture icon and
// name, the window's name as its tooltip and in its accessible name "‹program›, ‹window›". Placed after the middle they
// stand as one group against the clock's leading edge, and with the clock they are one unit in the middle of the bar.
// Each window keeps its control while it stays among them, so a switch is seen as the chosen one gliding to the front,
// and the focus stays on it. One that drops out fades out first and is let go once it has gone; one that comes in
// arrives as any control of the bar does. They give way into "more" before any command, the one used longest ago first
// and the one in front last (rekta.js runRank, :2849).
Repeater {
    id: host

    // The windows to show, the one used last first: each with uuid, app, title, icon, active, minimized, activate() and
    // toggleMinimized().
    required property var windows
    // The window in front on this screen, or null.
    required property var front
    // The bar they stand in; it lays out again when they change places.
    required property AppBar appBar
    readonly property var wanted: windows.map(window => window.uuid)
    // Each window by its uuid as of the last follow(): a list that lacks a window for a moment leaves its control
    // standing.
    property var settled: []

    function keys(): var {
        const list = [];
        for (let i = 0; i < shown.count; i++)
            list.push(shown.get(i).key);
        return list;
    }

    // The wanted windows in their order, ahead of those still leaving.
    function follow() {
        settled = windows.map(window => ({ key: window.uuid, window }));
        const now = keys();
        const target = wanted.concat(now.filter(key => !wanted.includes(key)));
        let placed = false;
        target.forEach((key, at) => {
            const was = keys().indexOf(key);
            if (was < 0)
                shown.insert(at, { key });
            else if (was !== at)
                shown.move(was, at, 1);
            placed = placed || was !== at;
        });
        if (placed)
            appBar.order++;
    }

    // A control that has faded out goes, unless its window came back meanwhile.
    function drop(key: string) {
        const at = keys().indexOf(key);
        if (at >= 0 && !wanted.includes(key))
            shown.remove(at);
    }

    onWantedChanged: Qt.callLater(follow)
    Component.onCompleted: follow()

    model: ListModel {
        id: shown
    }

    delegate: AppBarButton {
        id: control

        required property string key
        readonly property var window: host.settled.find(pair => pair.key === key)?.window ?? null
        // The row it holds still shows its window: a row that has taken another window is neither read nor pressed
        // until the bar follows the list again.
        readonly property bool ownRow: window !== null && window.uuid === key
        // What it says of its window while the row shows that window. Without it the control keeps what it said last:
        // while it fades out after its window has gone, and while its row shows another window.
        readonly property var says: ownRow ? ({ app: window.app, title: window.title, icon: window.icon }) : null
        // Its window's title as it said it last.
        property string title

        // Unseen until the bar has made room for it.
        held: true
        // The bar's glyph for a window stands in while the program has no picture icon.
        icon: "window"
        words: title !== "" ? `${text}, ${title}` : text
        tip: title
        running: true
        inFront: ownRow && window === host.front
        priority: inFront ? -1 : -2
        present: window !== null

        function say() {
            if (!says)
                return;
            text = says.app;
            title = says.title;
            picture = says.icon;
        }

        function leaveOnceGone() {
            if (!present && !fading)
                host.drop(key);
        }

        // Choosing the one in front that has the keyboard minimises it; any other comes to the front.
        onClicked: {
            if (!ownRow)
                return;
            if (window.active && !window.minimized)
                window.toggleMinimized();
            else
                window.activate();
        }
        onPresentChanged: Qt.callLater(leaveOnceGone)
        onFadingChanged: Qt.callLater(leaveOnceGone)

        onSaysChanged: say()
        Component.onCompleted: say()
    }
}
