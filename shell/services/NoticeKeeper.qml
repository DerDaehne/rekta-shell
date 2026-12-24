import QtQuick
import Notices

// Brings the notifications of the session back after a restart of the shell: the open ones, which their programs still
// know by their numbers, and the rows of those that ran out. They lie in a folder of the session's runtime directory,
// which is in memory and goes with the login, and hold until another session starts. In any session but rekta's own it
// serves nothing and keeps nothing.
// The file is a line for the session and one for each notification. What a program sends is added to it at once, before
// the program has its number, so a shell that ends at any moment loses none; soon after, the file is written anew.
// ponytail: jobs are not kept; a job that runs is announced anew by its program, a finished one is gone.
QtObject {
    id: keeper

    // XDG_SESSION_DESKTOP and XDG_SESSION_ID of the session the shell runs in.
    required property string sessionDesktop
    required property string sessionId
    required property NoticeBoard board
    required property NoticeServer server
    // The file as it was last written, or "" once a line was added to it.
    property string kept: ""
    property int addedLength: 0
    // In characters, about twice what a thousand ordinary notifications take. Beyond it the oldest stay in the list but do
    // not come back after a restart.
    readonly property int mostKept: 1000000

    readonly property Timer hold: Timer {
        interval: 100

        onTriggered: keeper.keep()
    }

    readonly property Connections boardChanges: Connections {
        target: keeper.board

        function onRowsChanged() {
            keeper.keepSoon();
        }
    }

    readonly property Connections serverChanges: Connections {
        target: keeper.server

        function onComing(number, fields) {
            keeper.keepAtOnce(number, fields);
        }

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

    // A later line of the same number says what changed. Until it is written anew, a new one counts as its toast does.
    function keepAtOnce(number: int, fields: var) {
        // A flood keeps the timer waiting.
        if (addedLength > mostKept)
            keep(fields.image);
        const sender = board.senderOf(fields.desktopEntry, fields.appName);
        const entry = { number, fields: Object.assign({}, fields, { appName: sender }) };
        const arrival = number in server.open ? {} : { time: Date.now(), unseen: fields.urgency !== NoticeBoard.Low };
        const added = line(Object.assign(entry, arrival));
        server.folder.append(`\n${added}`);
        addedLength += added.length;
        kept = "";
        keepSoon();
    }

    function line(value: var): string {
        return `${JSON.stringify(value)}\n`;
    }

    function keep(comingPicture = "") {
        const entries = snapshot();
        const text = line({ sessionId, lastNumber: server.lastNumber }) + newestLines(entries);
        if (text !== kept && server.folder.write(text))
            kept = text;
        addedLength = 0;
        server.folder.keepOnly([...entries.map(entry => entry.fields.image), comingPicture]);
    }

    function newestLines(entries: var): string {
        const lines = [];
        let room = mostKept;
        for (let i = entries.length - 1; i >= 0; i--) {
            const next = line(entries[i]);
            room -= next.length;
            if (room < 0)
                break;
            lines.unshift(next);
        }
        return lines.join("");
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
        const [session, ...entries] = text.split("\n").map(parsed);
        if (session?.sessionId !== sessionId)
            return;
        const found = joined(entries.filter(entry => Number.isInteger(entry?.number) && entry.fields instanceof Object));
        server.lastNumber = Math.max(session.lastNumber || 0, ...found.map(entry => entry.number));
        found.forEach(bringBack);
    }

    // A line that ends early or was never one of these is none.
    function parsed(text: string): var {
        try {
            return JSON.parse(text);
        } catch (error) {
            return null;
        }
    }

    // One entry for each number, in order of arrival; those that ran out have none and stay apart.
    function joined(entries: var): var {
        const found = new Map();
        entries.forEach((entry, index) => {
            const key = entry.number || `row ${index}`;
            found.set(key, Object.assign(found.get(key) ?? {}, entry));
        });
        return Array.from(found.values());
    }

    function bringBack(entry: var) {
        const notice = server.add(entry.number, entry.fields);
        if (entry.removed) {
            notice.dismiss();
            return;
        }
        notice.lastGeneration = true;
        notice.time = new Date(entry.time ?? Date.now());
        notice.unseen = entry.unseen ?? false;
        board.arrive(notice);
        if (entry.number === 0)
            notice.expire();
    }
}
