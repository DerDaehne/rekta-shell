pragma ComponentBehavior: Bound

import QtQuick
import Notices
import Rekta
import "../Rekta/Reveal.js" as Reveal

// The facet "meldungen", the notification centre: the board's list, newest first, a row each (live.md, "A growing
// list"). In sight, it has seen them all. A press on a row does what a press on its toast does, and the panel goes. A
// row pulled away past half its width, Delete on it, or its "entfernen" button is removed, and the focus goes to the
// next row; "alle entfernen", a quiet button at the end of the list, removes them all (live.md:142–147). The board
// offers undo for each removal. Rows that leave drift and fade, then the rest close the gap; rows that arrive or come
// back slide in from above while the rest make room (motion.md, "Arriving, leaving", "Reordering"). Home and End go to
// the first and the last row. The times in the rows are told against `now`, which is renewed once a minute, and only
// while the list is in sight.
// ponytail: a row arriving on top pushes the rows down also while the panel is scrolled away from the top; hold the
// rows read in place (or hold new ones back behind a count) once lists that long show up.
Column {
    id: messages

    required property NoticeBoard board
    property var locale: Qt.locale()
    // The wall clock, replaceable for tests.
    property var clock: () => new Date()
    property var now: clock()
    readonly property bool hasRows: shown.count > 0
    // Out of sight only the newest have a row, enough for the panel to come in full and as it was scrolled: each row takes about 0.6 MB and time at
    // every arrival. In sight the others join them a few a frame.
    // ponytail: a list left open builds them all; draw only those in view, as LongList does, once that shows.
    readonly property int roomOutOfSight: 20
    property int room: roomOutOfSight
    // Runs from 0 to 1 as all rows leave at once.
    property real allLeaving: 0

    // A row was pressed: its notification acted, or its app came forward.
    signal acted

    // The model follows the board's rows by their order of arrival, so rows that stay keep their item and its focus.
    // Both lists run newest first, and rows only come and go: drop the ones gone, then insert the ones new in place.
    function sync() {
        // In sight a row never gives up its place to an arrival: its item and the focus on it would go with it.
        if (visible && shown.count > 0) {
            const oldest = shown.get(shown.count - 1).order;
            room = Math.max(room, board.rows.findIndex(row => row.order === oldest) + 1);
        }
        const records = board.rows.slice(0, room);
        const orders = records.map(row => row.order);
        for (let k = shown.count - 1; k >= 0; k--) {
            if (!orders.includes(shown.get(k).order))
                shown.remove(k);
        }
        records.forEach((row, k) => {
            if (k < shown.count && shown.get(k).order === row.order)
                shown.set(k, fields(row));
            else
                shown.insert(k, fields(row));
        });
    }

    function makeRoom(most: int) {
        if (room === most)
            return;
        room = most;
        sync();
    }

    // Down to the bottom edge of a scrolled view, so that the list stands where it stood when it shows again.
    function roomToKeep(): int {
        const view = Reveal.scrollerOf(messages);
        const bottom = view ? view.contentY + view.height : 0;
        // A row's y counts from the top of the list, which starts below that of the view: never a row too few.
        return Math.max(roomOutOfSight, rowsInPlace().filter(row => row.y < bottom).length);
    }

    function fields(row: var): var {
        return {
            order: row.order,
            app: row.sender,
            summary: row.summary,
            body: row.body,
            icon: row.icon.toString(),
            stamp: row.time.getTime(),
            actions: JSON.stringify(board.actionsOf(row)),
            // A job carries its status and progress; a notification neither.
            jobStatus: row.notification?.isJob ? row.notification.status : "",
            jobWord: row.notification?.isJob ? row.notification.statusWord : "",
            jobRunning: row.notification?.isJob === true && row.notification.running,
            jobProgress: row.notification?.isJob ? row.notification.progress : -1
        };
    }

    function recordOf(order: int): var {
        return board.rows.find(row => row.order === order) ?? null;
    }

    function rowAt(index: int): MessageRow {
        return rowItems.itemAt(index) as MessageRow;
    }

    function rowsInPlace(): list<MessageRow> {
        return Array.from({ length: rowItems.count }, (_, k) => rowAt(k)).filter(row => row && !row.going);
    }

    // The next row takes the focus, else the one before, else what comes before the list.
    function remove(row: MessageRow) {
        if (row.holdsFocus) {
            const others = rowsInPlace();
            const at = others.indexOf(row);
            const next = others[at + 1] ?? others[at - 1];
            if (next)
                next.forceActiveFocus(Qt.TabFocusReason);
            else
                focusBefore();
        }
        row.leave();
    }

    // What rises after the title as the panel comes in, the rows as one part.
    function risingParts(): var {
        return hasRows ? [stack, clearAll] : [empty];
    }

    function removeAll() {
        if (allGoing.running)
            return;
        focusBefore();
        allGoing.start();
    }

    // Home and End go to the ends; Up and Down go to the row before or after the one holding the focus, also from its
    // buttons. Down from the last row goes on to "alle entfernen", Up from the first is left to the panel.
    function focusTargetFor(key: int, rows: list<MessageRow>): Item {
        if (key === Qt.Key_Home)
            return rows[0] ?? null;
        if (key === Qt.Key_End)
            return rows[rows.length - 1] ?? null;
        const step = key === Qt.Key_Up ? -1 : key === Qt.Key_Down ? 1 : 0;
        const at = rows.findIndex(row => row.holdsFocus);
        if (step === 0 || at < 0)
            return null;
        return rows[at + step] ?? (step > 0 ? clearAll : null);
    }

    function renewNow() {
        now = clock();
    }

    function focusBefore() {
        messages.nextItemInFocusChain(false)?.forceActiveFocus(Qt.BacktabFocusReason);
    }

    width: parent ? parent.width : 0
    topPadding: Tokens.spaceL
    bottomPadding: Tokens.spaceL
    spacing: Tokens.spaceM

    Component.onCompleted: sync()

    Keys.onPressed: event => {
        const target = focusTargetFor(event.key, rowsInPlace());
        if (!target)
            return;
        target.forceActiveFocus(Qt.TabFocusReason);
        event.accepted = true;
    }

    Connections {
        target: messages.board

        function onRowsChanged() {
            messages.sync();
        }
    }

    Binding {
        target: messages.board
        property: "listInSight"
        value: messages.visible
    }

    ListModel {
        id: shown
    }

    onVisibleChanged: {
        if (!visible)
            makeRoom(roomToKeep());
    }

    Timer {
        interval: 16
        running: messages.visible && messages.room < messages.board.rows.length
        repeat: true
        onTriggered: messages.makeRoom(messages.room + 5)
    }

    // Once a minute while in sight; coming into sight it catches up at once.
    Timer {
        objectName: "tick"
        interval: Calendar.untilNextMinute(messages.now)
        running: messages.visible
        repeat: true
        onTriggered: messages.renewNow()
        onRunningChanged: {
            if (running)
                messages.renewNow();
        }
    }

    // All rows leave together, as one row would (motion.md, "Arriving, leaving").
    NumberAnimation {
        id: allGoing

        target: messages
        property: "allLeaving"
        to: 1
        duration: Tokens.durationQuick
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeOut
        onFinished: {
            messages.board.remove(messages.board.rows);
            messages.allLeaving = 0;
        }
    }

    // What is empty, in a sentence where the rows would start (states.md, "Data states"; rekta.css:1017).
    Item {
        id: empty

        objectName: "empty"
        width: messages.width
        implicitHeight: 2 * Tokens.spaceM + emptyWords.height
        visible: !messages.hasRows

        Body {
            id: emptyWords

            y: Tokens.spaceM
            width: parent.width
            text: "keine meldungen"
            color: Tokens.color.textContrastHigh
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }

    Item {
        id: filled

        width: messages.width
        height: clearAll.y + clearAll.height
        visible: messages.hasRows
        x: messages.allLeaving * Geometry.rowLeaveDrift
        opacity: 1 - messages.allLeaving

        Column {
            id: stack

            width: parent.width

            Column {
                id: list

                // The focus ring travels within it (KeyboardHand).
                readonly property bool ringGroup: true

                objectName: "rows"
                width: parent.width

                add: RowArrival {}
                move: RowsMakeRoom {}

                Repeater {
                    id: rowItems

                    model: shown

                    delegate: MessageRow {
                        id: row

                        required property string jobStatus
                        required property string jobWord
                        required property real jobProgress
                        required property bool jobRunning

                        status: jobStatus
                        statusWord: jobWord
                        progress: jobProgress
                        progressShown: jobRunning
                        now: messages.now
                        locale: messages.locale

                        onPressed: {
                            messages.board.press(messages.recordOf(order));
                            messages.acted();
                        }
                        onActionPressed: identifier => {
                            const record = messages.recordOf(order);
                            // A job's verbs steer it where it stands: the row shows what it does next.
                            const steersJob = record.notification?.isJob === true;
                            messages.board.invokeAction(record, identifier);
                            if (!steersJob)
                                messages.acted();
                        }
                        onRemoving: messages.remove(row)
                        // Unless its notification closed meanwhile.
                        onGone: {
                            const record = messages.recordOf(order);
                            if (record)
                                messages.board.remove([record]);
                        }
                    }
                }
            }
        }

        Button {
            id: clearAll

            objectName: "clear"
            y: stack.y + stack.height + Tokens.spaceM
            variant: "quiet"
            text: "alle entfernen"
            onClicked: messages.removeAll()
        }
    }
}
