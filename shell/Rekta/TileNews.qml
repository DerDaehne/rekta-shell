pragma ComponentBehavior: Bound

import QtQuick

// Live tile news (motion.md, "Live tile news"; rekta.js tileUpdate(), :5118–5165), over duration-moderate. A peek, for a
// new number: the part that peeks as it was leaves upwards while the new one rises from below (Peek). A flip, as Rekta
// still names it, for a new status: everything the tile says peeks that way together, and the tile itself stands. A
// continuous reading is no news and changes in place. While held, news waits, and comes in one step when the tile is let
// go (live.md, "Holding still"); so does news told while a flip moves. News on several tiles at once comes one after
// another (Greet).
Item {
    id: news

    // Everything the tile says, which a flip moves; its first visible stat is what a peek moves, unless the tile marks a
    // part.
    required property Item content
    // The part the tile marks to peek (rekta.js:5127), a count.
    property TextRole marked: null
    property bool held: false
    // How long the news waits for its step among the tiles with news at once, in ms.
    property real wait: 0
    readonly property bool peeking: peek.target !== null
    // All of the content moves, for a new status.
    readonly property bool leafing: peeking && peek.target === content
    property var waiting: []

    // kind: "peek" (a new number), "flip" (a new status) or "" (a continuous reading). A newer number or reading ends a
    // peek still running at once. Under reduced motion duration-moderate is 0, so the change comes at once.
    function tell(kind: string, change: var) {
        if (held || waiting.length > 0 || hasToWait(kind)) {
            waiting.push({ kind, change });
            return;
        }
        show(kind, change);
    }

    // A flip runs to its end, and starts only from a tile at rest: all of the tile would jump otherwise.
    function hasToWait(kind: string): bool {
        return leafing || (peeking && kind === "flip");
    }

    function show(kind: string, change: var) {
        finish();
        wait = 0;
        if (kind !== "peek" && kind !== "flip") {
            change();
            return;
        }
        if (kind === "flip")
            startLeaf(change);
        else
            startPeek(change);
    }

    // Its step comes (Greet): the motion starts over behind the wait, nothing having moved yet.
    function waitFor(ms: real) {
        wait = ms;
        if (ms === 0)
            return;
        if (peekRun.running) {
            peek.phase = 0;
            peekRun.restart();
        }
    }

    function finish() {
        peekRun.stop();
        peek.target = null;
    }

    // The first visible stat in the content, also one that a row or box inside it holds.
    function firstStat(): Stat {
        return statIn(content);
    }

    function statIn(parent: Item): Stat {
        for (const item of parent.children) {
            if (!item.visible)
                continue;
            const stat = (item as Stat) ?? statIn(item);
            if (stat)
                return stat;
        }
        return null;
    }

    // What a part says, to tell whether the news changed it.
    function said(part: Item): string {
        const stat = part as Stat;
        return stat ? `${stat.value}\n${stat.label}` : (part as TextRole).text;
    }

    // The part as it was, to leave in its place.
    function copy(part: Item) {
        const stat = part as Stat;
        if (stat) {
            ghost.value = stat.value;
            ghost.label = stat.label;
            ghost.placeWidth = stat.placeWidth;
            ghost.width = stat.width;
            return;
        }
        markedGhost.text = marked.text;
        markedGhost.font = marked.font;
        markedGhost.color = marked.color;
        markedGhost.lineHeightFactor = marked.lineHeightFactor;
        markedGhost.wrapMode = marked.wrapMode;
        markedGhost.maximumLineCount = marked.maximumLineCount;
        markedGhost.elide = marked.elide;
        markedGhost.width = marked.width;
    }

    function startPeek(change: var) {
        const part = marked ?? firstStat();
        if (!part) {
            change();
            return;
        }
        const was = said(part);
        copy(part);
        peek.at = part.mapToItem(news, 0, 0);
        change();
        // A part that is gone after the change has no new number to bring in.
        if (!part.visible || said(part) === was)
            return;
        peek.to = part.mapToItem(news, 0, 0);
        peek.target = part;
        peekRun.restart();
        Greet.join(news);
    }

    // Out of sight no frame would take the picture, and nobody would see the news.
    function startLeaf(change: var) {
        if (!visible || !Window.window?.visible || Tokens.durationModerate === 0) {
            change();
            return;
        }
        peek.phase = 0;
        peek.change = change;
        peek.at = peek.to = content.mapToItem(news, 0, 0);
        peek.target = content;
        peekRun.restart();
        Greet.join(news);
    }

    function applyChange() {
        const change = peek.change;
        peek.change = null;
        if (change)
            change();
    }

    // What waited comes in one step, once let go or when asked (live.md, "Holding still"); a new status among it moves
    // all the tile says, as in rekta-core's tile (core/src/declare.c:667).
    function catchUp() {
        const list = waiting;
        const kind = list.some(w => w.kind === "flip") ? "flip" : list.some(w => w.kind === "peek") ? "peek" : "";
        if (list.length === 0 || hasToWait(kind))
            return;
        waiting = [];
        show(kind, () => list.forEach(w => w.change()));
    }

    function catchUpUnlessHeld() {
        if (!held)
            catchUp();
    }

    onHeldChanged: catchUpUnlessHeld()

    Peek {
        id: peek

        objectName: "peek"
        property Item target: null
        readonly property bool ofStat: (target as Stat) !== null
        // Where the part stood in the tile before the change, and where it stands after it: a count at the tile's
        // trailing edge moves when it gains or loses a digit.
        property point at
        property point to
        // The change of a new status, until the picture of the tile before it is taken.
        property var change: null

        // Should no frame take the picture, the change still comes before the new content shows.
        onPhaseChanged: {
            if (phase >= Geometry.peekInDelay)
                news.applyChange();
        }
    }

    // The wait before the peek, then the peek itself; its duration is the peek's own.
    SequentialAnimation {
        id: peekRun

        readonly property alias duration: peekMotion.duration

        objectName: "peekRun"
        onFinished: {
            peek.target = null;
            news.catchUpUnlessHeld();
        }

        PauseAnimation {
            duration: news.wait
        }
        NumberAnimation {
            id: peekMotion

            target: peek
            property: "phase"
            from: 0
            to: 1
            duration: Tokens.durationModerate
        }
    }

    // The stat or the marked part as it was, where it was, leaving through the tile's edge.
    Stat {
        id: ghost

        objectName: "ghost"
        visible: news.peeking && peek.ofStat
        x: peek.at.x
        y: peek.at.y
        opacity: 1 - peek.leaving
        Accessible.ignored: true
        transform: Translate {
            y: -Tokens.peekTravel * ghost.height * peek.leaving
        }
    }

    TextRole {
        id: markedGhost

        objectName: "markedGhost"
        visible: news.peeking && !peek.ofStat && !news.leafing
        x: peek.at.x
        y: peek.at.y
        opacity: 1 - peek.leaving
        Accessible.ignored: true
        transform: Translate {
            y: -Tokens.peekTravel * markedGhost.height * peek.leaving
        }
    }

    // The new one, rising where it now stands (rekta.js:5162); the part itself stays where its tile puts it.
    ShaderEffectSource {
        objectName: "incoming"
        visible: news.peeking
        sourceItem: peek.target
        hideSource: news.peeking
        x: peek.to.x
        y: peek.to.y + Tokens.peekTravel * height * (1 - peek.rising)
        width: peek.target?.width ?? 0
        height: peek.target?.height ?? 0
        opacity: peek.rising
    }

    // What the tile said before a new status, leaving as a picture that lives only while it moves.
    Loader {
        active: news.leafing

        sourceComponent: ShaderEffectSource {
            objectName: "before"
            live: false
            sourceItem: news.content
            width: news.content.width
            height: news.content.height
            x: peek.at.x
            y: peek.at.y - Tokens.peekTravel * height * peek.leaving
            opacity: 1 - peek.leaving
            // It may be told while the frame is still being drawn, when nothing may change.
            onScheduledUpdateCompleted: Qt.callLater(news.applyChange)
        }
    }
}
