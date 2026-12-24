import QtQuick
import Notices
import RektaShell.Notices

// Brings the notifications of the session back after a restart of the shell: the open ones, which their programs still
// know by their numbers, and the rows of those that ran out. They lie in a folder of the session's runtime directory,
// which is in memory and goes with the login, and hold until another session starts. In any session but rekta's own it
// serves nothing and keeps nothing.
// ponytail: jobs are not kept; a job that runs is announced anew by its program, a finished one is gone.
QtObject {
    id: keeper

    // XDG_SESSION_DESKTOP and XDG_SESSION_ID of the session the shell runs in.
    required property string sessionDesktop
    required property string sessionId
    required property NoticeBoard board
    required property NoticeServer server
    property string kept: ""

    readonly property Timer hold: Timer {
        interval: 100

        onTriggered: keeper.keep()
    }

    readonly property Connections boardChanges: Connections {
        target: keeper.board

        function onRowsChanged() {
            keeper.keepSoon();
        }

        function onPendingChanged() {
            keeper.keepSoon();
        }
    }

    readonly property Connections serverChanges: Connections {
        target: keeper.server

        function onChanged() {
            keeper.keepSoon();
        }
    }

    // The name is taken first, as programs listen only to its owner; a call that comes meanwhile waits for the event loop.
    function start() {
        if (sessionDesktop !== "rekta")
            return;
        server.serve();
        restore(server.folder.read());
        keep();
    }

    function keepSoon() {
        if (sessionDesktop === "rekta" && !hold.running)
            hold.start();
    }

    function keep() {
        const entries = snapshot();
        const text = JSON.stringify({ sessionId, lastNumber: server.lastNumber, entries });
        if (text === kept)
            return;
        kept = text;
        server.folder.write(text);
        server.folder.keepOnly(entries.map(entry => entry.fields.image));
    }

    // In order of arrival: the rows, those removed whose undo still runs, and the open ones the board shows no row for.
    function snapshot(): var {
        const records = [...board.rows, ...board.pending].filter(record => !record.notification?.isJob).sort((a, b) => a.order - b.order);
        const shown = new Set(records.map(record => record.notification?.number));
        const others = Object.values(server.open).filter(notice => !shown.has(notice.number));
        return [...records.map(entryOf), ...others.map(notice => ({ number: notice.number, fields: notice.fields }))];
    }

    // One whose toast still stands counts as unseen. The sender's name is kept as the board found it: the desktop
    // entries may not be read yet when it comes back.
    function entryOf(record: var): var {
        const notice = record.notification;
        const ranOut = { desktopEntry: record.desktopEntry, summary: record.summary, body: record.body, image: record.icon };
        return {
            number: notice?.number ?? 0,
            time: record.time.getTime(),
            unseen: record.unseen || record === board.showing,
            removed: board.pending.includes(record),
            fields: Object.assign({}, notice?.fields ?? ranOut, { appName: record.sender })
        };
    }

    function restore(text: string) {
        let state = null;
        try {
            state = JSON.parse(text);
        } catch (error) {
            return;
        }
        if (state.sessionId !== sessionId)
            return;
        server.lastNumber = state.lastNumber;
        state.entries.forEach(bringBack);
    }

    function bringBack(entry: var) {
        const ranOut = entry.number === 0;
        if (ranOut && entry.removed)
            return;
        const notice = server.add(entry.number, entry.fields);
        if (entry.removed) {
            notice.dismiss();
            return;
        }
        notice.lastGeneration = true;
        notice.time = new Date(entry.time ?? Date.now());
        notice.unseen = entry.unseen ?? false;
        board.arrive(notice);
        if (ranOut)
            notice.expire();
    }
}
