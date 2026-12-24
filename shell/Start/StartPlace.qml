pragma ComponentBehavior: Bound

import QtQuick
import Notices
import Rekta
import State

// The Start, after the shell's decision for it: glass over the windows, across the whole surface. Its pivot
// "start · alle apps" picks the place; the start place is a panorama of sections under a strip of their titles:
// "läuft", a tile for each open window, the most recent first, then "angeheftet", the pinned apps, then "heute", what
// plays and the newest notifications (Today), then "zuletzt", the files used last (Recent); "alle apps" is a
// panorama of the installed apps A–Z, a section for each initial, where a typed letter jumps to the next app it
// starts. It opens as the windows step back, its parts rising in waves from front to back, the pivot with the first
// section, and closes with all of them sinking away at once as the windows come forward: back with Escape, or forward
// after a press, the pressed tile last. While it comes, its tiles take keys and presses; while it goes, none. A letter
// typed in the start place searches, and so does what a calculation starts with: what is typed becomes the title,
// "suche" beside it, and the apps that match stand below as tiles, the other kinds as rows. Until then the
// start place shows Rekta's search field, "suchen", at the end of the pivot's row (stacked, under it), the way in for
// a pointer, a finger and an on-screen keyboard. The title is a line edited as a field is; Escape there closes the
// Start. An app's tile has a context menu that pins or unpins the app and, in "angeheftet", sizes its tile; each change
// offers undo in a toast, and Delete or Backspace unpins the focused pinned tile. A running window's menu also opens KWin's own menu
// for the window ("fenster"). A window that comes or goes while the Start shows brings its tile in or takes it out.
FocusScope {
    id: start

    // The open windows: {uuid, title, icon, lastActivated, stackingOrder, active, minimized, onAllDesktops, desktops (ids),
    // isOn(screen), activate()}.
    property var windows: []
    // The UUID of the window that had the keyboard when the Start opened, or of the one KWin would hand it on to when the
    // side panel had it; empty when none did. It gets the keyboard back unless a press chose where to go. Not the window
    // itself: the shell's model destroys that as the window closes.
    property string returnTo: ""
    // The window the leaving Start still owes the keyboard, until it has handed it back. KWin may give the Start the
    // keyboard it asked for only once it goes, or has gone.
    property string owedTo: ""
    // The side panel has the keyboard. It goes as the Start opens, and KWin would hand the keyboard on as it went: the
    // Start does so when it closes back (keyboardOwner).
    property bool panelHasKeyboard: false
    // The side panel shows (not merely mapped). It takes the keyboard a moment after it shows: the Start hands none back
    // meanwhile, as that request could reach KWin after the panel has taken it.
    property bool panelOpen: false
    // The screen the side panel shows on, and the id of the current virtual desktop.
    property var panelScreen: null
    property var desktop: ""
    // A window has the keyboard: KWin reports one active.
    property bool windowHasKeyboard: false
    // KWin has given the Start the keyboard since it set out to open. A window it activates before is passing through:
    // a surface over the Start that goes as the Start opens hands the keyboard to the last window first.
    property bool hadKeyboard: false
    // The open Start's surface has the keyboard.
    readonly property bool hasKeyboard: wanted && Window.active
    // The pinned apps: {id, name, icon, columns, rows, index, launch()}, `index` counting in start.json's list.
    property var pinned: []
    // The pinned apps as "angeheftet" shows them: `pinned` once its change has been made.
    property var shownPins: []
    // Writes start.json (StartFile): pin(id), unpin(index), resize(index, columns, rows), insert(index, entry),
    // replace(index, entry), entry(index), and its fault, "broken" while nothing may write over it. Null: no menus.
    property var pinFile: null
    // Shows the toast that offers undo after a change (Toaster); null for none.
    property var toaster: null
    // What the context menu acts on: {id, name, index, columns, rows, sized}; `id` is "" when no app is known, `index`
    // -1 when the app is not pinned, and `sized` holds in "angeheftet", where the sizes are offered.
    property var menuApp: null
    // The window of the menu's tile in "läuft", null on an app's tile.
    property var menuWindow: null
    // KWin answers windowMenuAsked: the fade-back it runs has the window menu (one from before an update may not).
    property bool kwinWindowMenu: false
    // Where the menu's tile stood as the menu opened; a scroll that moves it closes the menu.
    property point menuTileAt
    // The scrollers that hold the menu's tile, followed while the menu is open.
    property var menuScrollers: []
    // The installed apps, A–Z: {id, name, genericName, keywords, exec, icon, launch()}; null until they are known.
    property var apps: null
    // How often each app was started from the Start, by id: {id: count}; the more often, the nearer the front of the hits.
    property var starts: Object.create(null)
    // The unseen notifications by app id: {id: count}.
    property var unseen: Object.create(null)
    // The newest line by app id, such as what its player plays: {id: text}.
    property var lines: Object.create(null)
    // The System Settings pages, shaped as `apps` are; they are found, not listed.
    property var settings: []
    // The shell's commands: {text, keywords, run}, or {word, at(n)} for one that takes an amount (Rules.commandHits).
    property var commands: []
    // The search address of KDE's default web search, with \{@} for the text; "" without one.
    property string webSearch: ""
    // Opens an address in the user's browser.
    property var openUrl: null
    // Puts a text on the clipboard.
    property var copy: null
    // The locale's decimal separator, which a calculation writes its numbers with.
    property string decimalPoint: Qt.locale().decimalPoint
    // Draws a window's preview on its tile (PreviewTile.preview); null for none.
    property Component preview: null
    // What "heute" shows: the notifications and the choice of player.
    property NoticeBoard board: null
    property PlayerChoice playerChoice: null
    // "zuletzt" shows; off, it is not there and nothing reads the files used.
    property bool showRecent: true
    // closed, opening (the glass comes and the parts rise), open, or closing (the parts and the glass go); or
    // following a finger that swipes it open, and returning when the finger let go short of half its way; from open,
    // followingOut a finger that draws it down, and returningIn when that finger let go short of half its way.
    property string phase: "closed"
    // From opening until it has closed; the host shows its surface while this holds.
    readonly property bool shown: phase !== "closed"
    // From open() to close(): the Start is open or on its way.
    readonly property bool wanted: phase === "opening" || phase === "open"
    // A place that is leaving takes no more input: presses reach the app bar or the window below (rekta.css:1335, :1449).
    readonly property bool takesInput: shown && phase !== "closing" && phase !== "returning"
    // A finger has taken the closing along: the Start keeps the keyboard and its focus, but takes no keys or presses.
    readonly property bool fingerCloses: phase === "followingOut" || phase === "returningIn"
    // From open() to close(). KWin's fade-back steps the windows back when the surface takes the keyboard and brings
    // them forward when it gives it back; the surface, glass and blur, fades along with them. A finger taking the
    // closing along keeps it. Read from the phase itself: `wanted` and `fingerCloses` change one after the other, and
    // the keyboard must not drop between them.
    readonly property bool holdsKeyboard: wanted || phase === "followingOut" || phase === "returningIn"
    // A full-screen window lies beneath: the surface has to rise above it before that window gets the keyboard back.
    property bool overFullScreen: false
    // A window was asked to take the keyboard back, and KWin has not yet taken it from the Start, for a moment at most:
    // KWin may refuse that window.
    property bool handingBack: false
    // Leaving, or handing the keyboard back, and its surface still has it. Once it has not, KWin has handed it on, and
    // has closed every grabbing popup as it did. Without a window to hand it to, it is over once the Start has closed.
    readonly property bool leavesWithKeyboard: Window.active && (phase === "closing" || handingBack)
    readonly property bool turning: turner.running
    // A full-screen window keeps the Start's surface unmapped, and so without a size, until it opens.
    readonly property bool sized: width > 0 && height > 0
    readonly property var running: Rules.recentFirst(windows)
    // The windows as "läuft" shows them: `running` once its change has been made.
    property var shownRunning: []
    // The time of the last wheel event, to tell one gesture from the next.
    property double lastWheel: 0
    readonly property Item focusItem: Window.activeFocusItem
    // A tile unit and the space after it: a section is as wide as its units (site/site.css:80).
    readonly property real unitStep: Tokens.tileUnit + Tokens.spaceS
    // The loading line of "alle apps" keeps to the leading edge, at most six units wide.
    readonly property real sixUnits: 6 * Tokens.tileUnit + 5 * Tokens.spaceS
    // The strips stand as far in as the sections: space-xl sideways, space-m compact (rekta.css:1680, :1303).
    readonly property real stripInset: panorama.inset
    // The search keeps between the sections' edges. Sideways it is as many whole tile units as fit there, at most six,
    // in fixed cells (layout.md:220–221); compact it takes the whole width between them, its grid stretched as the
    // sections' grids are (layout.md:217–219).
    readonly property int searchUnits: Math.min(6, Math.floor((width - 2 * stripInset + Tokens.spaceS) / unitStep))
    readonly property real searchWidth: panorama.sideways ? searchUnits * unitStep - Tokens.spaceS : width - 2 * stripInset
    // The search field ends where the last column does, once that reaches into the strip's inset.
    readonly property real searchEnd: panorama.fit && panorama.contentEnd > width - 2 * stripInset ? Math.min(panorama.contentEnd, width) : width - stripInset
    readonly property real placeTop: pivot.height
    readonly property real placeHeight: height - placeTop
    // The panorama and the strip of the place the pivot has chosen.
    readonly property Panorama placePanorama: pivot.currentIndex === 0 ? panorama : appsPanorama
    readonly property Pivot placeStrip: pivot.currentIndex === 0 ? strip : appsStrip
    // What stands above the tiles for the arrow keys: the strip, or the panorama itself while the strip is aside.
    readonly property Item aboveTiles: placePanorama.stripAside ? placePanorama : placeStrip
    // The sections of "alle apps", [{title, first, count, units}] (Rules.letterSections).
    property var letterSections: []
    // The rows of tiles a section of "alle apps" holds under its heading; stacked, no letter splits.
    readonly property real letterRows: rowsOfLetters()
    // "angeheftet" is as many units wide as its tiles need in the rows it holds, at least four and only while it fits
    // with "heute" and "zuletzt" before the trailing inset; on a panorama past the window it keeps four (layout.md:258–260 against :33–34).
    readonly property int pinnedUnits: fittedPinnedUnits()
    // What was typed: the text of the search's line.
    property alias query: line.text
    // The search shows, or is on its way, in place of the pivot and the places.
    property bool searching: false
    // The place has begun to give way to the search's hits.
    property bool placeGivenWay: false
    // What the search shows as rows below the tiles: [{name, rows: [{text, lead, icon, glyph, key, run, best}]}]
    // (Rules.rowGroups).
    property var rowGroups: []
    // The rows of the latest hits. A change still waiting for its tiles to leave shows them too, when a newer one makes it
    // at once: no row takes words it gives up again in the same turn.
    property var rowsFound: []
    // How long one turn of the event loop may make tiles and rows or give rows words, in ms: a key or a frame waits no
    // longer for them, well inside two frames at 240 Hz. A turn always does one thing at least, so it gets on however short.
    property int makingTime: 2
    // As many rows as can be in view below the tiles: they take their words at once (wordRows).
    readonly property int rowsInView: Math.ceil((results.height - rowsColumn.y + results.contentY) / Tokens.controlHeight)
    // Rows still to take the words of the latest hits.
    property bool wordsLeft: false
    // The hit tiles shown; those made ahead wait hidden (makeAhead).
    property int tilesShown: 0
    // The pictures rows have loaded: Qt keeps them a while, so a row that takes one of them shows it at once.
    property var picturesLoaded: new Set()
    // Without any hit, the ways on as rows (Rules.waysOut).
    property var waysOut: []
    // What Escape does in a search: "close" closes the Start at once, "back" clears the search first like the other ways
    // back.
    property string searchEscape: "close"
    // The height of the screen the Start covers: a finger swiping up from its bottom edge opens the Start all the way
    // at half of it.
    property real screenHeight: height
    // How far of that way the finger has come, 0 to 1.
    property real fingerShare: 0
    // The opening a finger takes along, in ms since it began: where it stands, and its end, the last part landed.
    property real openingAt: 0
    property real openingTime: 0
    // The same for the closing back a finger takes along.
    property real closingAt: 0
    property real closingTime: 0
    // The way the windows are on: from where to where, 0 in front and 1 all the way back, and since when (windowsSetOff).
    property var windowsWay: ({
            from: 0,
            to: 0,
            since: 0
        })

    signal closed
    // Another program took the keyboard from the leaving Start before it handed it back. KWin closes every grabbing popup
    // then, so a popup still waiting for the hand-back must not show.
    signal keyboardTaken
    // The windows behind the Start stand `time` ms into its opening and go on from there: held (0), on (1) or back to
    // its beginning (-1). KWin's fade-back moves them, and the glass with them.
    signal windowsAt(real time, int pace)
    // The same on the way the windows come forward as the Start closes, from all the way back.
    signal windowsOutAt(real time, int pace)
    // KWin's own menu for a running window is asked for, its top left corner at `at` in the Start's window.
    signal windowMenuAsked(var window, point at)

    // The rows of tiles a section of `place` holds under its heading, `placeHeight` high; stacked, as many as it has.
    function rowsHeld(place: Panorama, placeHeight: real): real {
        if (!place.sideways)
            return Infinity;
        return Math.max(1, Math.floor((placeHeight - 2 * Tokens.spaceXl - headingMeasure.height - Tokens.spaceL + Tokens.spaceS) / unitStep));
    }

    // "alle apps" takes the rows it holds with its strip aside when its sections then all show whole, else those below the strip.
    function rowsOfLetters(): real {
        const free = rowsHeld(appsPanorama, appsPanorama.freeHeight);
        const parts = Rules.letterSections((apps ?? []).map(app => app.name), free);
        if (parts.length > 0 && appsPanorama.showsWhole(parts.map(part => part.units * unitStep)))
            return free;
        return rowsHeld(appsPanorama, appsPanorama.freeHeight - appsStrip.height);
    }

    // What a neighbour's scrollbar adds to its width, read from its content and the panorama's box, which the panorama's layout
    // does not write: "angeheftet" then follows in the same pass as the neighbour overflows. The box is the one with the
    // strip aside: while a section reaches out of the window and the strip stands, "angeheftet" keeps its four units anyway.
    function gutterOf(neighbour: Section): real {
        return neighbour.gutterIn(panorama.freeHeight, !panorama.sideways);
    }

    function fittedPinnedUnits(): int {
        // Not runningSection.visible: that is false while the Start is hidden, and the width would change as it shows.
        // Rekta's own gap, not panorama.gap: that one follows from the sections' widths, this one's among them.
        // The neighbours that overflow are wider by their scrollbar's gutter.
        const before = shownRunning.length > 0 ? runningSection.sectionWidth + gutterOf(runningSection) + Tokens.spaceXl : 0;
        const after = todaySection.sectionWidth + gutterOf(todaySection) + Tokens.spaceXl + (showRecent ? recentSection.sectionWidth + gutterOf(recentSection) + Tokens.spaceXl : 0);
        const free = panorama.width - 2 * panorama.inset - before - after;
        const room = Math.floor(free / unitStep);
        const rows = rowsHeld(panorama, panorama.freeHeight);
        let units = 4;
        while (units < room && pinnedGrid.rowsOf(shownPins, units) > rows)
            units++;
        // Overflowing at the widest it fits, the section is wider by its own gutter: a column less keeps the panorama whole.
        const overflows = pinnedGrid.rowsOf(shownPins, units) > rows;
        const gutterFits = units * unitStep + Geometry.scrollbarGutter <= free;
        return overflows && !gutterFits ? Math.max(4, units - 1) : units;
    }

    // An opening a finger has taken along goes on from where it stands, and so does the Start while its parts go.
    function open() {
        if (wanted || fingerCloses)
            return;
        if (phase === "following" || phase === "returning") {
            goOn();
            return;
        }
        if (phase === "closing" && turner.running) {
            comeBack();
            return;
        }
        setOut("opening");
        if (sized)
            turnIn();
    }

    // Called back while its parts go: they come in again from where they stand, the search and the focus as they were,
    // and the windows turn round.
    function comeBack() {
        // KWin turns them round as the surface asks for the keyboard anew, but not when it never saw the surface let go.
        if (fingerClock.running)
            windowsOutAt(closingAt, -1);
        glassOut.stop();
        owedTo = "";
        windowsSetOff(windowsStand(), 1, 0);
        phase = "opening";
        returnTo = keyboardOwner()?.uuid ?? returnTo;
        // The window asked to take the keyboard back passes through (hadKeyboard).
        if (handingBack || !Window.active)
            hadKeyboard = false;
        handingBack = false;
        // Left amid a change of place, it comes back with the place that showed.
        if (!searching)
            pivot.currentIndex = appsPlace.visible ? 1 : 0;
        turnIn();
    }

    // The Start sets out to open, `how`: "opening", or "following" a finger.
    function setOut(how: string) {
        quietly(() => turner.finish());
        endSearch();
        returnTo = keyboardOwner()?.uuid ?? returnTo;
        hadKeyboard = false;
        handingBack = false;
        owedTo = "";
        windowsSetOff(windowsStand(), how === "opening" ? 1 : 0, 0);
        panorama.goTo(0, false, true);
        appsPanorama.goTo(0, false, true);
        phase = how;
        glassOut.stop();
        pivot.focus = false;
        forgetTileFocus();
        body.visible = false;
    }

    // A finger `distance` px up from where it set down on the screen's bottom edge.
    // ponytail: the way is half the screen's height, and half of it alone decides; Rekta lets a flick decide before half
    // (motion.md:95–110). Take its rule.
    function followFinger(distance: real) {
        followSwipe(distance / (screenHeight / 2));
    }

    // A swipe up `share` of its whole way, a finger's from the bottom edge or the touchpad's: the whole opening, windows,
    // glass and parts, stands where the swipe has taken it. Under reduced motion nothing follows it.
    function followSwipe(share: real) {
        fingerShare = Math.min(1, Math.max(0, share));
        if (Tokens.reducedMotion)
            return;
        if (phase === "closed")
            setOut("following");
        standWithFinger();
    }

    // The opening where the finger has taken it, once its parts are planned. They are as the Start has its size: under a
    // full-screen window its surface maps only as the finger comes.
    function standWithFinger() {
        if (phase !== "following" || !sized)
            return;
        if (!turner.running)
            planFollowing();
        showAt(fingerShare * openingTime);
        windowsAt(openingAt, 0);
    }

    // Let go past half its way, the opening goes on from where it stands; short of it, the Start goes again.
    function letFingerGo() {
        const past = fingerShare >= 0.5;
        fingerShare = 0;
        if (phase === "following") {
            if (past)
                goOn();
            else
                runBack();
        } else if (past && Tokens.reducedMotion) {
            open();
        }
    }

    // The parts stand ready to turn in, held at whatever moment the finger names; not one lets go before the end, so
    // the opening can go back.
    function planFollowing() {
        turnIn();
        turner.paused = true;
        turner.keepsLanded = true;
        openingTime = turner.endOf(turner.arrivingTurns);
    }

    function showAt(time: real) {
        openingAt = time;
        turner.elapsed = time;
    }

    // On in its own times, and the Start takes the keyboard as after Meta. Let go before its parts were planned, it
    // opens as Meta opens it.
    function goOn() {
        if (!turner.running) {
            phase = "closed";
            open();
            return;
        }
        phase = "opening";
        windowsSetOff(0, 1, openingAt);
        windowsAt(openingAt, 1);
        runFinger(turner.elapsed, 1, false);
    }

    // The windows come forward the way they went, and the parts go with the glass as they show; the Start never takes the
    // keyboard.
    function runBack() {
        if (!turner.running) {
            returned();
            return;
        }
        phase = "returning";
        openingAt = Math.min(openingAt, FadeBack.duration);
        windowsAt(openingAt, -1);
        runFinger(openingAt, -1, false);
    }

    // The clock runs the opening, or with `closes` the closing, from `from` on or back.
    function runFinger(from: real, pace: int, closes: bool) {
        fingerClock.from = from;
        fingerClock.pace = pace;
        fingerClock.closes = closes;
        fingerClock.reset();
        fingerClock.start();
    }

    function fingerTick(time: real) {
        // Typing or a press has ended the turn meanwhile.
        if (!turner.running) {
            fingerClock.stop();
            return;
        }
        if (fingerClock.pace > 0)
            showAt(Math.min(openingTime, time));
        else
            openingAt = Math.max(0, time);
        if (fingerClock.pace > 0 && openingAt >= openingTime)
            landFinger();
        else if (fingerClock.pace < 0 && openingAt <= 0)
            returned();
    }

    function landFinger() {
        fingerClock.stop();
        turner.paused = false;
        turner.finish();
    }

    // At its beginning the Start is gone again, and the window that had the keyboard has kept it.
    function returned() {
        fingerClock.stop();
        quietly(() => turner.finish());
        turner.paused = false;
        body.visible = false;
        returnTo = "";
        hide();
    }

    // A finger `distance` px down from where it set down over the open Start.
    // ponytail: as for followFinger, half of the way alone decides, no flick (motion.md:95–110). Take Rekta's rule.
    function followFingerOut(distance: real) {
        followSwipeOut(distance / (screenHeight / 2));
    }

    // A swipe down over the open Start `share` of its whole way, a finger's or the touchpad's: the whole closing back,
    // parts, windows and glass, stands where the swipe has taken it, the Start keeping the keyboard. Under reduced motion
    // nothing follows.
    function followSwipeOut(share: real) {
        fingerShare = Math.min(1, Math.max(0, share));
        if (Tokens.reducedMotion)
            return;
        if (phase === "open")
            planClosing();
        if (phase !== "followingOut")
            return;
        showClosingAt(fingerShare * closingTime);
        windowsOutAt(closingAt, 0);
    }

    // Let go past half its way, the closing goes on from where it stands; short of it, it runs back to the open Start.
    function letFingerGoOut() {
        const past = fingerShare >= 0.5;
        fingerShare = 0;
        if (phase === "followingOut") {
            if (past)
                goOut();
            else
                runBackIn();
        } else if (past && Tokens.reducedMotion) {
            close(null);
        }
    }

    // The windows set off behind the Start, `elapsed` ms ago: KWin's fade-back moves them, and the Start keeps count here to
    // stay until they are in front again.
    // ponytail: counted from the Start's own change, a frame or two before KWin moves them; have the fade-back tell where
    // they stand should the difference ever show.
    function windowsSetOff(from: real, to: real, elapsed: real) {
        windowsWay = {
            from: from,
            to: to,
            since: Date.now() - elapsed
        };
    }

    function windowsStand(): real {
        return FadeBack.progress(windowsWay.from, windowsWay.to, Date.now() - windowsWay.since);
    }

    function windowsLeft(): real {
        return Math.max(0, FadeBack.wayTime(windowsWay.from, windowsWay.to) - (Date.now() - windowsWay.since));
    }

    // The parts stand ready to go as after Escape, held at whatever moment the finger names. A change of place still
    // running ends first: held back or let go, the finger finds the place that was called.
    function planClosing() {
        quietly(() => turner.finish());
        phase = "followingOut";
        turnOut(true, null);
        turner.paused = true;
        turner.keepsLanded = true;
        closingTime = Math.max(turner.handOverAt, FadeBack.duration);
    }

    function showClosingAt(time: real) {
        closingAt = time;
        turner.elapsed = time;
    }

    // On in its own times, the windows and the keyboard as after Escape.
    function goOut() {
        phase = "closing";
        windowsSetOff(1, 0, closingAt);
        windowsOutAt(closingAt, 1);
        runFinger(closingAt, 1, true);
        makeWay();
    }

    // Back the same way in the same times; the Start stays open with the keyboard and the focus it had.
    function runBackIn() {
        phase = "returningIn";
        windowsOutAt(closingAt, -1);
        runFinger(closingAt, -1, true);
    }

    function closingTick(time: real) {
        showClosingAt(Math.min(closingTime, Math.max(0, time)));
        if (fingerClock.pace > 0 && closingAt >= closingTime)
            landFinger();
        else if (fingerClock.pace < 0 && closingAt <= 0)
            stayed();
    }

    function stayed() {
        fingerClock.stop();
        quietly(() => turner.drop());
        turner.paused = false;
        phase = "open";
    }

    // Under the press at `point` in the Start the nearest scroller is off its top: a finger moving down scrolls it.
    function scrollsDownAt(point: point): bool {
        return scrollerAt(body, point)?.atYBeginning === false;
    }

    // The innermost scroller under `point` in `item`, or null. Not by childAt: an overlay that only reads the wheel lies
    // above the panorama's scroller.
    function scrollerAt(item: Item, point: point): Flickable {
        for (const child of item.children) {
            const at = item.mapToItem(child, point.x, point.y);
            if (!child.visible || !child.contains(at))
                continue;
            const view = scrollerAt(child, at) ?? (child as Flickable);
            if (view?.interactive)
                return view;
        }
        return null;
    }

    // A place called up (motion.md, "Place called up"): the Start rises over the windows and sinks away again.
    function turnIn() {
        turn(null, body, {
            waves: waves,
            arrives: Qt.vector2d(0, Tokens.arriveDistance)
        });
    }

    // What `place` shows, in waves from front to back, whatever shows first being first: the pivot with the first
    // section, each section after it a wave later, four waves at most, and the search field and the strip with the
    // third. Stacked, the field stands under the title and comes with it. A section goes by its scroller: a layer on
    // itself would come between the sections of its panorama.
    function waves(place: Item): var {
        if (place === body && searching)
            return [[searchTitle, results]];
        const inApps = place === appsPlace || (place === body && appsPlace.visible);
        const all = [place === body ? [pivot] : [], [], inApps ? [appsStrip] : [strip], []];
        if (!inApps)
            all[panorama.sideways ? 2 : 0].push(searchField);
        if (inApps && letterSections.length === 0)
            all[0].push(appsState);
        const sections = (inApps ? appsPanorama : panorama).sectionItems().filter(section => turner.shows(section));
        sections.forEach((section, k) => all[Math.min(k, Geometry.greetSteps)].push(section.scroller));
        return all;
    }

    // `pressed` is the tile that was pressed to leave; without one the Start goes back the way it came.
    function close(pressed: Tile) {
        if (fingerCloses) {
            goOut();
            return;
        }
        leave({
            back: pressed === null,
            pressed: pressed
        });
    }

    // Turns the Start out; forward, after a choice, no window gets the keyboard back.
    function leave(options: var) {
        if (!wanted)
            return;
        phase = "closing";
        if (!options.back)
            returnTo = "";
        windowsSetOff(windowsStand(), 0, 0);
        makeWay();
        turnOut(options.back, options.pressed);
    }

    function turnOut(back: bool, pressed: Tile) {
        turn(body, null, {
            back: back,
            pressed: pressed,
            waves: waves,
            leaves: Qt.vector2d(0, Tokens.nudgeDistance)
        });
    }

    function toggle() {
        if (wanted || fingerCloses)
            close(null);
        else
            open();
    }

    // Back clears a search first, then goes to the start place, then out of the Start.
    function back() {
        if (query !== "")
            query = "";
        else if (pivot.currentIndex > 0)
            pivot.select(0);
        else
            close(null);
    }

    // A navigation during a turn ends that turn first; that landing is not the new turn's.
    function quietly(work: var) {
        turner.going = true;
        work();
        turner.going = false;
    }

    // A turn takes the parts at rest, as a swap does, and holds their opacity alone.
    function turn(from: Item, to: Item, options: var) {
        presence.complete();
        fingerClock.stop();
        turner.paused = false;
        quietly(() => turner.go(from, to, options));
        // Under reduced motion the turn lands at once.
        if (!turner.running)
            landed();
    }

    function landed() {
        if (phase === "closing")
            hideOnceGone();
        else if (phase === "opening")
            phase = "open";
    }

    // Closed once both the parts and the glass have gone.
    function hideOnceGone() {
        if (!turner.running && !glassOut.running)
            hide();
    }

    // The windows come forward with the glass as the parts go, and the keyboard goes back, as KWin hands it on only when a
    // surface goes and the Start's stays mapped. Not once another surface has taken the keyboard from the Start, or the
    // side panel is on its way to take it: the hand-back would take it from that surface again.
    function makeWay() {
        glassOut.interval = Math.round(windowsLeft());
        if (glassOut.interval > 0)
            glassOut.restart();
        owedTo = hadKeyboard && !Window.active ? "" : returnTo;
        if (overFullScreen && !Tokens.reducedMotion)
            surfaceRises.restart();
        else
            handKeyboardBack();
    }

    function handKeyboardBack() {
        if (owedTo === "" || !Window.active)
            return;
        const owed = owedTo;
        owedTo = "";
        if (!panelOpen)
            giveKeyboardBack(owed);
    }

    // To the window that had it; when that one has closed or been minimised meanwhile, to the most recent window that
    // still shows, as KWin hands it on when the active window goes. Activating a minimised window would bring it back.
    // ponytail: windows on other virtual desktops count too; the shell follows no virtual desktops yet.
    function giveKeyboardBack(owed: string) {
        const shown = running.filter(window => !window.minimized);
        const next = shown.find(window => window.uuid === owed) ?? shown[0];
        if (!next)
            return;
        handingBack = true;
        handBackLimit.restart();
        next.activate();
    }

    // The window that has the keyboard, or the one KWin hands it on to as the side panel goes: the most recently activated
    // that is not minimised, on the current virtual desktop and on the panel's screen (Workspace::activateNextWindow).
    // ponytail: assumes KWin's default separate screen focus; with it off KWin would also take a window of another screen.
    function keyboardOwner(): var {
        const active = windows.find(window => window.active);
        if (active || !panelHasKeyboard)
            return active;
        return Front.windowOn(windows, panelScreen, desktop);
    }

    function showPlace(index: int) {
        startPlace.visible = index === 0;
        appsPlace.visible = index !== 0;
    }

    function goToPlace(index: int) {
        forgetTileFocus();
        // To "alle apps" the start place goes towards the leading edge and the apps follow it; back, the mirror.
        const forward = (index === 0 ? 1 : -1) * (start.LayoutMirroring.enabled ? -1 : 1);
        turn(index === 0 ? appsPlace : startPlace, index === 0 ? startPlace : appsPlace, {
            back: index === 0,
            waves: waves,
            leaves: Qt.vector2d(forward * Tokens.arriveDistance, 0),
            arrives: Qt.vector2d(-forward * Tokens.arriveDistance, 0)
        });
    }

    function hide() {
        phase = "closed";
        returnTo = "";
        pivot.currentIndex = 0;
        endSearch();
        followRunning();
        closed();
    }

    // A Start that opens again, or has closed, shows no search.
    function endSearch() {
        presence.complete();
        searching = false;
        placeGivenWay = false;
        query = "";
        hitsFollow.waitsFor = "";
        showSearchView(false);
        found.clear();
        tilesShown = 0;
        rowGroups = [];
        rowsFound = [];
        wordsLeft = false;
        waysOut = [];
    }

    // A key that acts on the hits finds them made: those still to follow what was typed, then a change still waiting.
    function makeHits() {
        if (hitsFollow.waitsFor !== "") {
            hitsFollow.waitsFor = "";
            followHits(true);
        }
        presence.finish();
        if (wordsLeft)
            wordRows(countRows(rowsFound));
    }

    function askHits() {
        hitsFollow.waitsFor = "frame";
        Window.window?.update();
    }

    function followTakenFrame() {
        if (hitsFollow.waitsFor !== "turn")
            return;
        hitsFollow.waitsFor = "";
        followHits(false);
    }

    // What was typed stands in the next frame; what it finds follows once that frame has been taken (hitsFollow), so no
    // work for the hits holds a letter up: the hits may follow a short pause (collections.md:36), the text in the field never.
    function followQuery() {
        if (searching && query !== "")
            askHits();
        else
            refresh();
    }

    // The search is a view of the place, not a place (collections.md, "Search and filters"): it comes and goes without a
    // turn, and what it shows comes and goes as items do (Presence). It follows what was typed, never amid a turn.
    function refresh() {
        if (turning)
            return;
        if (query !== "" && !searching) {
            showSearch();
        } else if (query === "" && searching) {
            hideSearch();
        } else if (searching) {
            hitsFollow.waitsFor = "";
            followHits(false);
        }
    }

    // The hits of what was typed show once the tiles and rows they need are made, or at once with all of them (`atOnce`).
    function followHits(atOnce: bool) {
        if (!searching || turning)
            return;
        const matched = matching();
        showWhenMade(matched, matchingRows(matched), atOnce);
    }

    function showWhenMade(matched: var, rows: var, atOnce: bool) {
        if (!makeAhead(matched.tiles, rows, atOnce)) {
            hitsFollow.waitsFor = "rows";
            Qt.callLater(start.makeMore, matched, rows);
            return;
        }
        hitsFollow.waitsFor = "";
        rowsFound = rows;
        if (placeGivenWay)
            filter(matched);
        else
            giveWayToHits(matched);
    }

    // A Start that goes shows no hits that come late: what is still to make stops, and a closed Start ends the search.
    function makeMore(matched: var, rows: var) {
        if (hitsFollow.waitsFor === "rows" && !turning)
            showWhenMade(matched, rows, false);
    }

    // The tiles and rows the hits need are made ahead, hidden, a few per turn of the event loop unless `atOnce`: making a
    // tile takes about a millisecond, a row half of one, and loading a picture the first time up to a few. A group of rows
    // keeps the rows it made, so typing on or erasing gives rows other words (showRows); it makes rows only past the most
    // it has shown, each with the words it will show, and loads the pictures not loaded yet. True once all are made.
    function makeAhead(tiles: var, groups: var, atOnce: bool): bool {
        const turn = {
            atOnce: atOnce,
            done: 0,
            until: Date.now() + makingTime
        };
        return makeTilesAhead(tiles, turn) && groups.every(group => makeRowsAhead(group, turn));
    }

    function turnUsedUp(turn: var): bool {
        return !turn.atOnce && turn.done > 0 && Date.now() >= turn.until;
    }

    function makeTilesAhead(tiles: var, turn: var): bool {
        const made = tileIds();
        for (const app of tiles.filter(app => !made.includes(app.id))) {
            if (turnUsedUp(turn))
                return false;
            found.append(tileOf(app, false));
            turn.done++;
        }
        return true;
    }

    function makeRowsAhead(group: var, turn: var): bool {
        const made = rowSection(group.name).made;
        for (const [k, entry] of group.rows.entries()) {
            if (k < made.count && picturesLoaded.has(entry.icon))
                continue;
            if (turnUsedUp(turn))
                return false;
            makeRowAhead(made, k, entry);
            turn.done++;
        }
        return true;
    }

    // A row past those made, or the picture of one made.
    function makeRowAhead(made: Repeater, k: int, entry: var) {
        if (k < made.count) {
            pictureLoader.source = entry.icon;
        } else {
            made.model.append({});
            (made.itemAt(k) as SearchRow).entry = entry;
        }
        picturesLoaded.add(entry.icon);
    }

    function rowSection(group: string): Item {
        return rowSections.itemAt(Rules.rowGroupNames.indexOf(group));
    }

    function showSearchView(shown: bool) {
        showTitle(shown);
        showResults(shown);
    }

    // The search's title stands where the pivot stood, and its line has the keys while it shows.
    function showTitle(shown: bool) {
        pivot.visible = !shown;
        searchTitle.visible = shown;
        line.focus = shown;
    }

    function showResults(shown: bool) {
        results.visible = shown;
        if (shown) {
            startPlace.visible = false;
            appsPlace.visible = false;
            results.contentY = 0;
        } else {
            showPlace(pivot.currentIndex);
        }
    }

    function partsIn(item: Item): var {
        return turner.partsOf(item).map(part => part.item);
    }

    // What the Start shows changes: the parts in view go, and those in view after `apply` come. The parts are taken
    // with nothing moving: a fading item draws through a layer whose source Qt puts beside it, and that is no part.
    function swap(apply: var, arriving: int) {
        presence.complete();
        forgetTileFocus();
        presence.change(partsIn(body), [], apply, () => partsIn(body), arriving);
    }

    // What was typed stands at once in place of the pivot, as a field's text does (navigation.md:686–701), and its line
    // takes the keys from the search field, so an on-screen keyboard stays up.
    function showSearch() {
        searching = true;
        presence.complete();
        showTitle(true);
        askHits();
    }

    // The place's parts leave and the hits arrive below the title. A tile may have come since the letter: the parts
    // are taken with nothing moving, as in swap().
    function giveWayToHits(matched: var) {
        placeGivenWay = true;
        presence.complete();
        const shown = matched.tiles;
        const going = partsIn(body).filter(part => !isIn(part, searchTitle));
        presence.change(going, [], () => {
            showResults(true);
            showHits(shown);
        }, () => partsIn(results), shown.length + countRows(rowsFound));
    }

    // ponytail: the parts the place brings back are counted only once it shows, so past sixty the hits still leave in
    // motion before the place stands at once; count them beforehand if that shows.
    // A line that had the keys hands them back to the field. Erased before the place gave way, the place stands as it was.
    function hideSearch() {
        searching = false;
        hitsFollow.waitsFor = "";
        const typing = line.activeFocus;
        const back = () => {
            showSearchView(false);
            if (typing)
                searchField.focusInput();
            found.clear();
            tilesShown = 0;
            rowGroups = [];
            rowsFound = [];
            wordsLeft = false;
            waysOut = [];
        };
        if (!placeGivenWay) {
            back();
            return;
        }
        placeGivenWay = false;
        swap(back, 0);
    }

    // The apps that match what was typed, as tiles and rows (Rules.appHits), read here and not bound: a binding on
    // `query` may lag behind its handler.
    function matching(): var {
        return Rules.appHits(query === "" ? [] : apps ?? [], query, starts, searchUnits);
    }

    // The rows below the tiles, read fresh like the apps; the first is the best hit when no app has a tile.
    function matchingRows(appHits: var): var {
        if (query === "")
            return [];
        return Rules.rowGroups({
            apps: appHits.rows,
            windows: windows,
            settings: settings,
            commands: commands,
            decimalPoint: decimalPoint,
            copy: copy
        }, query, starts, appHits.tiles.length === 0);
    }

    function countRows(groups: var): int {
        return groups.reduce((count, group) => count + group.rows.length, 0);
    }

    // Going on typing or erasing: the hits that no longer match go, the new ones come, and the rest close up.
    function filter(matched: var) {
        presence.finish();
        const shown = matched.tiles;
        const kept = new Set(shown.map(app => app.id));
        const tiles = hitTiles();
        const before = new Set(tiles.map(tile => tile.appId));
        const coming = shown.filter(app => !before.has(app.id)).map(app => app.id);
        const going = tiles.filter(tile => !kept.has(tile.appId));
        const staying = tiles.filter(tile => kept.has(tile.appId));
        presence.change(going, staying, () => showHits(shown), () => hitTiles().filter(tile => coming.includes(tile.appId)), coming.length);
    }

    function showHits(shown: var) {
        showRows();
        waysOut = shown.length === 0 && rowsFound.length === 0 ? Rules.waysOut(query.trim(), webSearch, openUrl) : [];
        showTiles(shown);
    }

    // The rows take the words of the latest hits; ponytail: they change without motion while typing on, give them
    // Presence like the tiles if that shows.
    function showRows() {
        rowGroups = rowsFound;
        for (let k = 0; k < rowSections.count; k++)
            rowSections.itemAt(k).worded = 0;
        wordRows(rowsInView);
    }

    // The rows take their words in reading order and show as they do: at least `least` at once, the rest a few per turn
    // of the event loop, as other words and another picture take up to a tenth of a millisecond a row.
    function wordRows(least: int) {
        const turn = {
            least: Math.max(1, least),
            worded: 0,
            until: Date.now() + makingTime
        };
        wordsLeft = !rowsFound.every(group => wordGroup(rowSection(group.name), group.rows, turn));
        if (wordsLeft)
            Qt.callLater(start.wordMoreRows);
    }

    // The group's rows take their words from the first still waiting for them; false once the turn is used up. The rows
    // show together, as the group learns how many have words, so each row is not shown anew for every row after it.
    function wordGroup(section: Item, rows: var, turn: var): bool {
        let k = section.worded;
        for (; k < rows.length; k++, turn.worded++) {
            if (turn.worded >= turn.least && Date.now() >= turn.until)
                break;
            (section.made.itemAt(k) as SearchRow).entry = rows[k];
        }
        section.worded = k;
        return k === rows.length;
    }

    function wordMoreRows() {
        if (wordsLeft && !turning)
            wordRows(0);
    }

    // Brings the hit tiles in line with `shown`, step by step, so that a tile that stays is the same tile; a tile made
    // ahead takes its place.
    function showTiles(shown: var) {
        const byId = new Map(shown.map(app => [app.id, app]));
        for (const step of Rules.steps(tileIds(), shown.map(app => app.id))) {
            if (step.remove !== undefined)
                found.remove(step.remove);
            else if (step.move !== undefined)
                found.move(step.move, step.to, 1);
            else
                found.insert(step.insert, tileOf(byId.get(step.id), true));
        }
        for (let k = 0; k < found.count; k++)
            found.setProperty(k, "hit", true);
        tilesShown = found.count;
    }

    function tileOf(app: var, hit: bool): var {
        return {
            appId: app.id,
            label: app.name,
            image: app.icon,
            glyphName: Rules.ownGlyph(app.id),
            hit: hit
        };
    }

    // The apps of the hit tiles and of those made ahead, in the order of their model.
    function tileIds(): var {
        return Array.from({
            length: found.count
        }, (_, k) => found.get(k).appId);
    }

    function hitTiles(): var {
        return hitsGrid.children.filter(item => (item as AppTile)?.hit === true);
    }

    function launchApp(appId: string) {
        (apps ?? []).find(app => app.id === appId)?.launch();
    }

    // The tiles of "angeheftet", in its order.
    function pinTiles(): var {
        return Array.from({
            length: pinnedRepeater.count
        }, (_, k) => pinnedRepeater.itemAt(k));
    }

    // The pinned apps change: the tiles of apps no longer pinned leave, the others glide to their places and sizes, and
    // those of newly pinned apps arrive (motion.md:125, :234–235); at once while the Start is hidden or turns, the turn being
    // the arrival.
    function followPinned() {
        // A change still waiting is made first, as it was meant: its tiles leave before this one is weighed.
        presence.finish();
        // The pins are worked out anew whenever the apps change, mostly to the same.
        if (Rules.samePins(pinned, shownPins))
            return;
        const next = pinned;
        const tiles = pinTiles();
        const kept = new Set(next.map(app => app.id));
        const before = new Set(tiles.map(tile => tile.appId));
        const coming = next.filter(app => !before.has(app.id)).map(app => app.id);
        const going = tiles.filter(tile => !kept.has(tile.appId));
        const staying = tiles.filter(tile => kept.has(tile.appId));
        keepFocusPast(tiles, going, staying, pinnedSection);
        // What the menu offers was read from the list as it was.
        menu.close(false);
        if (!shown || turning) {
            showPins(next);
            return;
        }
        presence.change(going, staying, () => showPins(next), () => pinTiles().filter(tile => coming.includes(tile.appId)), coming.length);
    }

    function showPins(list: var) {
        shownPins = list;
        stepTo(pinnedModel, pinTiles().map(tile => tile.appId), list.map(app => app.id), id => ({
                    appId: id
                }));
        pinnedGrid.order = pinTiles();
    }

    // Brings `model` in line with the keys `to`, a new row made by `rowOf(key)`, step by step, so that an item that stays is the same item.
    function stepTo(model: ListModel, from: var, to: var, rowOf: var) {
        for (const step of Rules.steps(from, to)) {
            if (step.remove !== undefined)
                model.remove(step.remove);
            else if (step.move !== undefined)
                model.move(step.move, step.to, 1);
            else
                model.insert(step.insert, rowOf(step.id));
        }
    }

    // The tiles of "läuft", in its order.
    function runningTiles(): var {
        return Array.from({
            length: runningRepeater.count
        }, (_, k) => runningRepeater.itemAt(k));
    }

    // A window comes or goes: as for the pinned apps, the tiles of windows gone leave, the others glide to their places
    // and those of new windows arrive (motion.md:351, :234); at once while the Start is hidden or turns. The pinned apps'
    // motion is the same one, so whatever takes the Start's parts finds every tile at rest.
    function followRunning() {
        const next = running;
        const from = runningTiles().map(tile => tile.uuid);
        const to = next.map(window => window.uuid);
        // The same windows in the same order, as when KWin restacks them: nothing comes, goes or moves. Nor while the Start
        // goes, when the window that takes the keyboard back comes to the front: its tile moves once the Start is closed.
        const onlyReordered = from.length === to.length && from.every(uuid => to.includes(uuid));
        if (Rules.steps(from, to).length === 0 || (phase === "closing" && onlyReordered)) {
            shownRunning = next;
            return;
        }
        presence.finish();
        const tiles = runningTiles();
        const kept = new Set(next.map(window => window.uuid));
        const before = new Set(tiles.map(tile => tile.uuid));
        const coming = next.filter(window => !before.has(window.uuid)).map(window => window.uuid);
        const going = tiles.filter(tile => !kept.has(tile.uuid));
        const staying = tiles.filter(tile => kept.has(tile.uuid));
        keepFocusPast(tiles, going, staying, runningSection);
        if (going.includes(menu.control))
            menu.close(false);
        if (!shown || turning) {
            showRunning(next);
            return;
        }
        presence.change(going, staying, () => showRunning(next), () => runningTiles().filter(tile => coming.includes(tile.uuid)), coming.length);
    }

    // The focus on a tile that leaves goes to the next one that stays, at the end to the one before, and without any to
    // the control before `section` (collections.md, "Removing entries").
    function keepFocusPast(tiles: var, going: var, staying: var, section: Item) {
        const at = tiles.findIndex(tile => tile.activeFocus && going.includes(tile));
        if (at >= 0)
            (staying.find(tile => tiles.indexOf(tile) > at) ?? staying[staying.length - 1] ?? section.nextItemInFocusChain(false))?.forceActiveFocus();
    }

    function showRunning(list: var) {
        shownRunning = list;
        stepTo(runningModel, runningTiles().map(tile => tile.uuid), list.map(window => window.uuid), id => ({
                    uuid: id
                }));
        runningGrid.order = runningTiles();
    }

    // A tile asks for its context menu at `at`, in the tile. `id` is its app's, "" when none is known; `inPinned` offers
    // the sizes too; a running window's tile offers KWin's menu for its window. The menu opens at that point, turned to
    // stay in the Start, with the first item it may choose in focus.
    function openMenu(tile: Tile, at: point, id: string, inPinned: bool) {
        const app = (apps ?? []).find(known => Rules.sameApp(known.id, id)) ?? null;
        const pin = pinned.find(known => Rules.sameApp(known.id, id)) ?? null;
        menuApp = {
            id: app?.id ?? pin?.id ?? "",
            name: app?.name ?? pin?.name ?? "",
            index: pin?.index ?? -1,
            columns: pin?.columns ?? 1,
            rows: pin?.rows ?? 1,
            sized: inPinned && pin !== null
        };
        menuWindow = (tile as PreviewTile)?.window ?? null;
        sizeRows().forEach((row, k) => row.checked = Rules.pinSizes[k].columns === menuApp.columns && Rules.pinSizes[k].rows === menuApp.rows);
        menu.close(false);
        menu.control = tile;
        menu.openAt(0);
        // Only an open menu's rows are shown, so the first one it may choose is found once it is open.
        if (menu.focusedIndex() >= 0)
            menu.focusAt(Math.max(0, menu.items().findIndex(item => !item.disabled)));
        const place = Placement.at(tile.mapToItem(start, at.x, at.y), menu.measured(), Qt.size(width, height));
        menu.x = place.x;
        menu.y = place.y;
        menu.side = place.side;
        followMenuTile(tile);
    }

    // The menu's size items, in the order of Rules.pinSizes.
    function sizeRows(): var {
        return Array.from(menu.rows).filter(row => row.objectName === "size");
    }

    // A scroll that moves the menu's tile closes the menu; one that leaves the tile where it was does not (rekta.js:3608).
    function followMenuTile(tile: Tile) {
        menuTileAt = tile.mapToItem(start, 0, 0);
        const scrollers = [];
        for (let at = tile.parent; at; at = at.parent) {
            if (at instanceof Flickable)
                scrollers.push(at);
        }
        menuScrollers = scrollers;
    }

    function menuTileMoved() {
        const now = menu.control?.mapToItem(start, 0, 0) ?? null;
        if (!now || Math.abs(now.x - menuTileAt.x) > Geometry.contextMenuScrollSlop || Math.abs(now.y - menuTileAt.y) > Geometry.contextMenuScrollSlop)
            menu.close(false);
    }

    function forgetMenuTile() {
        menuScrollers = [];
    }

    // Why the menu cannot do what an item says, or "" when it can.
    function menuBlocked(): string {
        if (menuApp?.id === "")
            return "keine app bekannt";
        return pinFile?.fault === "broken" ? "start.json ist beschädigt" : "";
    }

    function choose(item: MenuItem) {
        const app = menuApp;
        const size = sizeRows().indexOf(item);
        if (item === windowRow)
            openKWinMenu();
        else if (size >= 0)
            resizeApp(app, Rules.pinSizes[size]);
        else if (app.index >= 0)
            unpinApp(app, menu.control);
        else
            pinApp(app);
    }

    // KWin's menu stands where this one stood, as a level would, and the focus waits on the tile as it would after a
    // choice: Escape in KWin's menu gives the Start the keyboard back.
    function openKWinMenu() {
        const at = menu.mapToItem(null, 0, 0);
        const window = menuWindow;
        menu.close(menu.focusedIndex() >= 0);
        windowMenuAsked(window, at);
    }

    // A change to start.json shows a toast that offers to undo it.
    function tell(text: string, undo: var) {
        toaster?.show(text, {
            undo: undo
        });
    }

    // A newly pinned app goes to the end, one unit.
    function pinApp(app: var) {
        if (!pinFile.pin(app.id))
            return;
        tell(`${app.name} angeheftet`, () => {
            const at = pinned.find(known => Rules.sameApp(known.id, app.id))?.index ?? -1;
            if (at >= 0)
                pinFile.unpin(at);
        });
    }

    // Unpinning the focused tile hands the focus to the next tile, at the end to the one before, and without any to the
    // control before the section in the focus order (collections.md:240–250).
    // ponytail: an undo counts by the index the entry had; a change made meanwhile elsewhere can shift it; look the place up by app id once pins can be reordered.
    function unpinApp(app: var, tile: Tile) {
        const focused = tile?.activeFocus ?? false;
        const leaving = presence.waiting?.going ?? [];
        const tiles = pinTiles().filter(each => each === tile || !leaving.includes(each));
        const at = tiles.indexOf(tile);
        const next = focused ? tiles[at + 1] ?? tiles[at - 1] ?? pinnedSection.nextItemInFocusChain(false) : null;
        const entry = pinFile.entry(app.index);
        if (!pinFile.unpin(app.index))
            return;
        next?.forceActiveFocus();
        tell(`${app.name} gelöst`, () => pinFile.insert(app.index, entry));
    }

    function resizeApp(app: var, size: var) {
        if (size.columns === app.columns && size.rows === app.rows)
            return;
        const entry = pinFile.entry(app.index);
        if (pinFile.resize(app.index, size.columns, size.rows))
            tell(`${app.name}: ${size.name}`, () => pinFile.replace(app.index, entry));
    }

    // Delete or Backspace unpins the focused tile of "angeheftet" (navigation.md:656).
    function unpinFocused() {
        const tile = pinTiles().find(pinTile => pinTile.activeFocus);
        const app = pinned.find(known => known.id === tile?.appId);
        if (!app || !pinFile)
            return;
        unpinApp({
            id: app.id,
            name: app.name,
            index: app.index
        }, tile);
    }

    // Ctrl+Z goes to the key layers, where an open undo toast takes it.
    function passUndo(event: KeyEvent): bool {
        const command = (event.modifiers & (Qt.ControlModifier | Qt.MetaModifier)) !== 0;
        return event.key === Qt.Key_Z && command && !(event.modifiers & Qt.ShiftModifier) && KeyLayers.dispatch(event, focusItem);
    }

    // Enter without a tile or row in focus acts on the best hit: the first tile, pressed in its centre, else the first row.
    function pressFirstHit() {
        makeHits();
        (hitTiles()[0] ?? searchRows()[0])?.activated();
    }

    // A row of the search was chosen: it acts and the Start goes forward, with no tile pressed.
    function chooseRow(row: var) {
        row.run();
        leave({
            back: false,
            pressed: null
        });
    }

    // The search's rows in reading order, under their headings, or the ways on below the empty sentence. A group's first
    // rows are those it shows; the rest wait hidden for their words or a later search (makeAhead).
    function searchRows(): var {
        const isRow = item => (item as SearchRow) !== null;
        const rows = [];
        for (let k = 0; k < rowSections.count; k++) {
            const group = rowSections.itemAt(k);
            rows.push(...group.children.filter(isRow).slice(0, Math.min(group.worded, group.rows.length)));
        }
        return rows.concat(waysOutColumn.children.filter(isRow));
    }

    function press(tile: Tile, act: var) {
        act();
        close(tile);
    }

    function allTiles(): var {
        return [...runningGrid.children, ...pinnedGrid.children, ...hitsGrid.children].filter(item => (item as Tile) !== null).concat(today.entries(), recent.entries(), letterTiles());
    }

    // The tiles of the section being read, in reading order.
    function readTiles(): var {
        const section = placePanorama.sectionItems()[placePanorama.currentIndex];
        return reachableTiles().filter(tile => isIn(tile, section));
    }

    // The tiles of "alle apps", in the app model's order.
    function letterTiles(): var {
        return appsPanorama.sectionItems().reduce((tiles, section) => tiles.concat(section.tiles()), []);
    }

    // The section of "alle apps" that holds the app at `index` of the app model.
    function sectionOf(index: int): int {
        return letterSections.findIndex(part => index < part.first + part.count);
    }

    // "alle apps" files the apps anew under their sections when the apps change or the rows a section holds do. A section
    // keeps its tiles while it holds the same apps, before a change in its place and after one at the end. The app in
    // focus, else the first of the section being read, stays in view.
    function regroup() {
        const kept = keptApp();
        const listed = apps ?? [];
        const old = [...appsPanorama.sectionParent.children];
        letterSections = Rules.letterSections(listed.map(app => app.name), letterRows);
        const parts = letterSections.map(part => listed.slice(part.first, part.first + part.count));
        const tail = Rules.sameTail(old.map(section => section.partApps), parts);
        const front = old.slice(0, old.length - tail);
        const ends = old.slice(old.length - tail);
        const fronts = parts.length - tail;
        front.slice(fronts).forEach(dropSection);
        letterSections.forEach((part, k) => fillSection(k < fronts ? front[k] : ends[k - fronts], part, parts[k]));
        // A new section comes last, and QML moves one only by taking it out and putting it back.
        if (front.length < fronts)
            ends.forEach(moveSectionToEnd);
        keepInView(kept);
        // A kept tile moves with its section, and its open menu would stand beside it.
        menuTileMoved();
    }

    function dropSection(section: var) {
        // Out of the panorama at once: destroy() takes it only later.
        section.parent = null;
        section.destroy();
    }

    // By way of another item in the same window, so that Qt keeps what the tiles draw with (QQuickItem::setParentItem).
    function moveSectionToEnd(section: var) {
        section.parent = appsPlace;
        section.parent = appsPanorama.sectionParent;
    }

    // Shows `part` with its apps in `section`, or in a new one without; its tiles stay while its apps do. The apps go in
    // after createObject(), which would copy the list and its items, so that no later list could be the same.
    function fillSection(section: var, part: var, partApps: var) {
        const shown = section ?? letterSection.createObject(appsPanorama.sectionParent, {
            part: part
        });
        shown.part = part;
        if (Rules.sameItems(shown.partApps, partApps))
            return;
        shown.partApps = partApps;
        followApps(shown, partApps);
    }

    // Brings the tiles of a section in line with its apps: those that stay keep their item, and take a new name or icon.
    function followApps(section: var, partApps: var) {
        const model = section.model;
        const byId = new Map(partApps.map(app => [app.id, app]));
        const ids = Array.from({
            length: model.count
        }, (_, k) => model.get(k).appId);
        stepTo(model, ids, partApps.map(app => app.id), id => ({
                    appId: id,
                    name: byId.get(id).name,
                    icon: byId.get(id).icon
                }));
        partApps.forEach((app, k) => {
            const row = model.get(k);
            if (row.name !== app.name)
                renameTile(model, k, app.name);
            if (row.icon !== app.icon)
                model.setProperty(k, "icon", app.icon);
        });
        section.arrange();
    }

    // What an open menu offers was read under the old name, so it closes.
    function renameTile(model: var, k: int, name: string) {
        if (Rules.sameApp(model.get(k).appId, menuApp?.id ?? ""))
            menu.close(false);
        model.setProperty(k, "name", name);
    }

    // The app that stays in view when "alle apps" regroups: {id, focused}, or null without one.
    function keptApp(): var {
        const tiles = letterTiles();
        const focused = tiles.findIndex(tile => tile.activeFocus);
        const at = focused >= 0 ? focused : letterSections[appsPanorama.currentIndex]?.first ?? -1;
        return tiles[at] ? {
            id: tiles[at].appId,
            focused: focused >= 0
        } : null;
    }

    function keepInView(kept: var) {
        const at = kept ? (apps ?? []).findIndex(app => app.id === kept.id) : -1;
        if (at < 0)
            return;
        appsPanorama.goTo(sectionOf(at), false, true);
        if (kept.focused)
            letterTiles()[at].forceActiveFocus();
    }

    function inAllApps(): bool {
        return !searching && pivot.currentIndex === 1;
    }

    // A key typed in "alle apps" jumps to the next app it starts, and its section glides flush left; a turn still running
    // ends first, as typing ends it. Stacked, the section goes to the top at once, so that the focus can then bring an app
    // further down it into view.
    function jump(key: string) {
        turner.finish();
        const tiles = letterTiles();
        const at = TileFocus.jumpTarget(tiles.map(tile => tile.name), tiles.findIndex(tile => tile.activeFocus), key);
        if (at < 0)
            return;
        appsPanorama.goTo(sectionOf(at), false, !appsPanorama.sideways);
        tiles[at].forceActiveFocus();
    }

    // The tiles a key can reach, in reading order of their sections; those of a hidden view are not visible.
    function reachableTiles(): var {
        return [...allTiles(), ...searchRows()].filter(tile => tile.opens && tile.visible);
    }

    // The strip, the panorama and a heading keep it too.
    function loseFocusIn(box: Item) {
        for (const child of box.children) {
            child.focus = false;
            loseFocusIn(child);
        }
    }

    // A tile, or the list, keeps its focus in the Start's scope while hidden or disabled and takes keys again once
    // shown, so the Start opens, and goes to another place or view, with nothing in focus.
    function forgetTileFocus() {
        for (const tile of [...allTiles(), ...searchRows()])
            tile.focus = false;
        loseFocusIn(startPlace);
        loseFocusIn(appsPlace);
        if (!pivot.activeFocus)
            forceActiveFocus();
    }

    // Past the tiles, right goes to "alle apps", left back to "start" and up to the place's strip; a search has none of
    // them, and up goes to its line.
    function pastTheTiles(direction: string) {
        if (searching && direction === "up")
            line.forceActiveFocus();
        else if (searching)
            return;
        else if (direction === "right")
            pivot.select(1);
        else if (direction === "left")
            pivot.select(0);
        else if (direction === "up")
            aboveTiles.forceActiveFocus();
    }

    // Up and down between the pivot, the strip and the tiles, when no tile has the focus: down goes the way into the place
    // (pivot or search field, strip, first tile of the section being read), up the way back; with nothing in focus, down
    // goes to the first tile.
    function moveBetweenRows(direction: string): bool {
        const onStrip = placeStrip.activeFocus;
        const inPanorama = placePanorama.activeFocus || headingFocused();
        if (direction === "down" && (pivot.activeFocus || searchField.inputFocus) && !searching)
            aboveTiles.forceActiveFocus();
        else if (direction === "up" && searchField.inputFocus)
            pivot.forceActiveFocus();
        else if (direction === "down" && (onStrip || inPanorama))
            readTiles()[0]?.forceActiveFocus();
        else if (direction === "up" && (onStrip || (inPanorama && placePanorama.stripAside)))
            pivot.forceActiveFocus();
        else if (direction === "up" && inPanorama)
            placeStrip.forceActiveFocus();
        else
            return false;
        return true;
    }

    // Arrows move the focus to the nearest tile that way, across the sections.
    // ponytail: this rule is the shell's own from before Rekta had one; 0.6.0 has it for a grid of tiles: shared row or
    // column first, of two as near the better aligned, at the edge focus stays (navigation.md:703–716, :642).
    function moveFocus(direction: string) {
        const tiles = reachableTiles();
        const from = tiles.find(tile => tile.activeFocus);
        if (!from) {
            moveFromNoTile(direction, tiles);
            return;
        }
        const rects = tiles.map(tile => tile.mapToItem(start, 0, 0, tile.width, tile.height));
        const next = TileFocus.neighbour(rects[tiles.indexOf(from)], rects, direction);
        if (next >= 0)
            tiles[next].forceActiveFocus();
        else
            pastTheTiles(direction);
    }

    function moveFromNoTile(direction: string, tiles: var) {
        if (moveBetweenRows(direction))
            return;
        if (direction === "down" && tiles.length > 0)
            tiles[0].forceActiveFocus();
        else if (direction !== "up" && direction !== "down" && !headingFocused())
            pastTheTiles(direction);
    }

    function headingFocused(): bool {
        return placePanorama.sectionItems().some(section => section.headingFocused);
    }

    function isIn(item: Item, box: Item): bool {
        for (let at = item; at; at = at.parent) {
            if (at === box)
                return true;
        }
        return false;
    }

    // Scrolls the nearest scroller just far enough that what takes the focus there is whole in view, by arrow, by Tab or
    // by a typed letter: a section, the hits, or a stacked panorama (a sideways one brings it in itself). A row's ring
    // stands outside it, so the hits keep its room too.
    function reveal(item: Item) {
        const view = scrollerOf(item);
        if (!view)
            return;
        (view as Scroller)?.elastic.rest();
        const at = item.mapToItem(view.contentItem, 0, 0);
        const room = ringRoomOf(view);
        view.contentY = shownFrom(view.contentY, view.height, view.contentHeight, at.y - room, item.height + 2 * room);
        view.contentX = shownFrom(view.contentX, view.width, view.contentWidth, at.x, item.width);
    }

    // What a scroller keeps clear for a ring beyond a focus it scrolls in (the hits and a sideways section have some).
    function ringRoomOf(view: var): real {
        return view.ringRoom ?? 0;
    }

    // The nearest scroller around `item`; a stacked section does not scroll, its panorama does.
    function scrollerOf(item: Item): Flickable {
        for (let at = item?.parent ?? null; at; at = at.parent) {
            const view = at as Flickable;
            if (view?.interactive)
                return view;
        }
        return null;
    }

    // Where a scroller showing `size` of `content` from `scrolled` scrolls to, so that `length` from `start` shows whole.
    function shownFrom(scrolled: real, size: real, content: real, start: real, length: real): real {
        if (start < scrolled)
            return Math.max(0, start);
        if (start + length > scrolled + size)
            return Math.min(Math.max(0, content - size), start + length - size);
        return scrolled;
    }

    // One wheel gesture is one step: events less than wheel-latch apart belong together (layout.md). Only a sideways wheel
    // changes the place; over the chosen place's panorama, once it shows and while it is sideways, only the panorama's
    // pastEnd does, so a gesture that reaches the end on its way stops there. A stacked panorama leaves the wheel alone
    // and says nothing.
    function wheel(event: WheelEvent) {
        if (placePanorama.visible && placePanorama.sideways && placePanorama.contains(placePanorama.mapFromItem(body, event.x, event.y)))
            return;
        const now = Date.now();
        const fresh = now - lastWheel > Tokens.durationWheelLatch;
        lastWheel = now;
        if (fresh)
            pivot.select((event.angleDelta.x || event.pixelDelta.x) < 0 ? 1 : 0);
    }

    function goesBack(event: KeyEvent): bool {
        return event.key === Qt.Key_Escape || event.key === Qt.Key_Back || (event.key === Qt.Key_Left && (event.modifiers & Qt.AltModifier) !== 0);
    }

    // Text typed without Ctrl, Alt or Meta; Shift only makes a capital. A search starts with a letter, one with a case
    // (QML's regular expressions know no \p{L}; scripts without one come through an input method, not a single key), or
    // with what a calculation starts with, and goes on with any character that prints, a space too.
    function typesText(event: KeyEvent): bool {
        const text = event.text;
        if (text === "" || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0)
            return false;
        if (query === "")
            return text.length === 1 && (text.toLowerCase() !== text.toUpperCase() || Calc.canStart(text, decimalPoint));
        return !/[\u0000-\u001f\u007f]/.test(text);
    }

    // A key that acts on the hits makes their change first.
    function arrow(direction: string) {
        bringPlaceIn();
        makeHits();
        moveFocus(direction);
    }

    // In "alle apps" a key that prints, other than a space, jumps; elsewhere it would search.
    // ponytail: jumping on any printing key is Rekta 0.5.0's; 0.6.0 takes letters and digits only (rekta.js:186).
    function jumpsInAllApps(event: KeyEvent): bool {
        return inAllApps() && event.text.length === 1 && /\S/.test(event.text) && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0;
    }

    // Home and End go to the first and the last app of "alle apps" (the focused panorama and strip take them first).
    function toTheFirstOrLastApp(event: KeyEvent): bool {
        const tiles = letterTiles();
        if (!inAllApps() || (event.key !== Qt.Key_Home && event.key !== Qt.Key_End) || tiles.length === 0)
            return false;
        tiles[event.key === Qt.Key_Home ? 0 : tiles.length - 1].forceActiveFocus();
        return true;
    }

    // Typing shows the search at once: a turn still running ends in its end state first, as a navigation that comes
    // while a turn runs finishes it (rekta.js:396–397, :713–714). What is typed goes in at the line's caret.
    function typeOn(text: string) {
        bringPlaceIn();
        turner.finish();
        takeKeysToLine();
        line.insert(line.cursorPosition, text);
    }

    // Text put in the search field, by keys or an input method, starts the search as typing does; spaces alone do not.
    function searchFrom(text: string) {
        if (text === "")
            return;
        searchField.text = "";
        if (text.trim() !== "")
            typeOn(text);
    }

    // Backspace while a hit has the focus erases in the line as it would there.
    function eraseBack() {
        takeKeysToLine();
        eraseTo(Math.max(0, line.cursorPosition - 1));
    }

    // Erases from the caret to `to`, a step of its own for Ctrl+Z: moving the caret ends the step before, where a
    // removal alone would join the typing before it.
    function eraseTo(to: int) {
        line.deselect();
        line.moveCursorSelection(to);
        line.remove(line.selectionStart, line.selectionEnd);
    }

    // Typing on from a hit goes back to the line, which then takes the keys. A line that loses the focus loses its
    // selection, so there is none to replace here.
    function takeKeysToLine() {
        if (line.visible)
            line.forceActiveFocus();
    }

    // The line's keys a terminal has, the same on every desktop: Qt binds Ctrl+U and Ctrl+K per platform, and its
    // Ctrl+U copies the whole line before erasing it. Ctrl+W erases the spaces before the caret and the word before
    // them. A paste keeps its first line, a search being one line.
    function editLine(event: KeyEvent): bool {
        if (line.readOnly)
            return false;
        const ctrl = event.modifiers === Qt.ControlModifier;
        if (ctrl && event.key === Qt.Key_U)
            eraseTo(0);
        else if (ctrl && event.key === Qt.Key_K)
            eraseTo(line.length);
        else if (ctrl && event.key === Qt.Key_W)
            eraseTo(line.text.slice(0, line.cursorPosition).search(/\S*\s*$/));
        else if (event.matches(StandardKey.Paste))
            pasteFirstLine();
        else
            return false;
        return true;
    }

    // ponytail: the lines after the first go in and out again, so Ctrl+Z after pasting several brings them back before
    // it takes the paste; read the clipboard through a hidden line first if that shows.
    function pasteFirstLine() {
        const from = line.selectionStart;
        line.paste();
        const pasted = line.text.slice(from, line.cursorPosition);
        line.remove(from + pasted.split(/[\r\n]/)[0].length, line.cursorPosition);
    }

    function isEnter(event: KeyEvent): bool {
        return event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
    }

    // Every key goes while the Start comes, as a navigation always does: typing, to search or to jump, ends the turn,
    // arrows move the focus while it runs on, and Enter on a tile ends it and acts. Escape in a search closes the Start
    // at once unless searchEscape says back; the other ways back clear the search first.
    function useKey(event: KeyEvent): bool {
        const directions = {
            [Qt.Key_Left]: "left",
            [Qt.Key_Right]: "right",
            [Qt.Key_Up]: "up",
            [Qt.Key_Down]: "down"
        };
        if (event.key === Qt.Key_Escape && query !== "" && searchEscape !== "back")
            close(null);
        else if (goesBack(event))
            back();
        else if (jumpsInAllApps(event))
            jump(event.text);
        else if (typesText(event))
            typeOn(event.text);
        else if (event.key === Qt.Key_Backspace && query !== "")
            eraseBack();
        else if (event.key in directions)
            arrow(directions[event.key]);
        else if (isEnter(event) && query !== "")
            pressFirstHit();
        else if (KeyLayers.removesEntry(event))
            unpinFocused();
        else
            return toTheFirstOrLastApp(event) || pagesThePlace(event);
        return true;
    }

    // PageUp and PageDown scroll a stacked place from anywhere, as they scroll a page wherever the focus is, but not one
    // that gives way to a search.
    function pagesThePlace(event: KeyEvent): bool {
        return !searching && placePanorama.visible && placePanorama.pageKey(event, false);
    }

    // A key for the tiles finds the chosen place in view: a place change still taking the last place out ends, as a
    // navigation ends it (navigation.md:109–111).
    function bringPlaceIn() {
        if (turner.running && !turner.handedOver)
            turner.finish();
    }

    focus: true
    Accessible.role: Accessible.Pane
    Accessible.name: "start"

    onFocusItemChanged: reveal(focusItem)
    onPinnedChanged: followPinned()
    onRunningChanged: followRunning()
    onWantedChanged: menu.close(false)
    onHasKeyboardChanged: {
        if (hasKeyboard)
            hadKeyboard = true;
    }
    Window.onActiveChanged: {
        if (Window.active) {
            if (!surfaceRises.running)
                handKeyboardBack();
            return;
        }
        if (phase === "closing" && !handingBack)
            keyboardTaken();
        handingBack = false;
    }
    // A window took the keyboard from the open Start, one that came or one brought forward from elsewhere: the Start
    // goes forward, as after a choice in it, and the window keeps the keyboard.
    // ponytail: Rekta has no rule for a place called up whose focus another program takes; forward until it gives one.
    onWindowHasKeyboardChanged: {
        if (windowHasKeyboard && hadKeyboard)
            leave({
                back: false,
                pressed: null
            });
    }
    onSizedChanged: {
        if (sized && phase === "opening" && !turner.running)
            turnIn();
    }
    onWidthChanged: {
        menu.close(false);
        standWithFinger();
    }
    onHeightChanged: {
        menu.close(false);
        standWithFinger();
    }
    Component.onCompleted: {
        showPins(pinned);
        showRunning(running);
    }
    onQueryChanged: followQuery()
    onSearchUnitsChanged: refresh()
    onAppsChanged: {
        refresh();
        regroup();
    }
    onLetterRowsChanged: regroup()

    // An open menu keeps every key; Ctrl+Z goes on to the undo toast.
    Keys.onPressed: event => {
        if (menu.open || (wanted && (passUndo(event) || useKey(event))))
            event.accepted = true;
    }

    // The mouse's back button; Qt on Wayland reports every wl_pointer event, the mouse's too, as a TouchPad, never a finger.
    TapHandler {
        acceptedButtons: Qt.BackButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onTapped: start.back()
    }

    // Whole while the Start shows: KWin's fade-back fades the surface in as the windows step back and out as they come
    // forward, so the glass and the blur behind it go together.
    Rectangle {
        objectName: "glass"
        anchors.fill: parent
        color: Tokens.color.glass
        visible: start.shown
    }

    // KWin answers an activation at once; a busy shell has read that answer up to half a second late.
    // ponytail: a fixed bound for a hand-back KWin never acts on; the app bar's popups wait that long then.
    Timer {
        id: handBackLimit

        interval: 1000
        onTriggered: start.handingBack = false
    }

    // The glass goes as the windows come forward, for the rest of their way; then the Start empties.
    Timer {
        id: glassOut

        objectName: "glassOut"
        onTriggered: start.hideOnceGone()
    }

    // KWin raises a full-screen window over the Start's layer the moment it has the keyboard, and the surface tells KWin its
    // new layer only with the next frame: the hand-back waits for the frame after it.
    FrameAnimation {
        id: surfaceRises

        objectName: "surfaceRises"
        onTriggered: {
            if (currentFrame < 2)
                return;
            stop();
            start.handKeyboardBack();
        }
    }

    // Runs the opening or the closing a finger has let go on or back from where it stood.
    FrameAnimation {
        id: fingerClock

        property real from: 0
        property int pace: 1
        property bool closes: false

        onTriggered: {
            const time = from + pace * elapsedTime * 1000;
            if (closes)
                start.closingTick(time);
            else
                start.fingerTick(time);
        }
    }

    // The hits wait for the frame that shows what was typed: for it to begin, then for Qt to have taken its items, which
    // it says from its render thread once done. A frame already on its way when the key came began before, so it does
    // not count. An animation's tick would not do: with several windows shown, Qt advances animations on a timer, not
    // after a frame.
    Connections {
        id: hitsFollow

        // "frame" until that frame begins, "sync" until its items are taken, "turn" until the event loop comes round,
        // "rows" until the tiles and rows they need are made, "" while the hits wait for nothing.
        property string waitsFor: ""
        readonly property bool running: waitsFor !== "" || start.wordsLeft

        objectName: "hitsFollow"
        target: start.Window.window
        enabled: running

        function onAfterAnimating() {
            if (waitsFor === "frame")
                waitsFor = "sync";
        }

        // A render loop on the GUI thread says so amid the frame, before drawing it: an item the hits take away then
        // would be drawn without its window (a Shape's software node crashes on it). So the hits follow on the next turn.
        function onAfterSynchronizing() {
            if (waitsFor !== "sync")
                return;
            waitsFor = "turn";
            Qt.callLater(start.followTakenFrame);
        }
    }

    Presence {
        id: presence

        objectName: "presence"
    }

    // A change of place, or a turn to the other one, closes the menu.
    Connections {
        target: pivot

        function onCurrentIndexChanged() {
            menu.close(false);
        }
    }

    PlaceTurn {
        id: turner

        // While one turn is ended to start the next: that landing is not the Start's.
        property bool going: false

        objectName: "turn"

        onLanded: {
            if (!going)
                start.landed();
        }
    }

    // The Start as one place: its pivot and whichever of its places shows, or the search.
    Item {
        id: body

        objectName: "body"
        anchors.fill: parent
        visible: false

        // A sideways wheel or a swipe goes to the place beside, a navigation like any other, also while a turn runs; a
        // search, or a Start on its way out, stays where it is. Over a place's sideways panorama the panorama says when a
        // gesture goes past its end (Panorama.pastEnd): the wheel there is its alone, and so is a swipe while it scrolls;
        // one that fits has nothing to flick, and a swipe over its sections is the Start's.
        DragHandler {
            property real dx: 0

            target: null
            enabled: start.wanted && !start.searching
            yAxis.enabled: false
            grabPermissions: (start.placePanorama.fit ? PointerHandler.CanTakeOverFromItems : 0) | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
            onActiveTranslationChanged: {
                if (active)
                    dx = activeTranslation.x;
            }
            onActiveChanged: {
                if (!active && dx !== 0)
                    pivot.select(dx < 0 ? 1 : 0);
                dx = 0;
            }
        }

        // A finger drawing down over the open Start takes its closing back along; a mouse scrolls or selects. Only a
        // gesture that sets out mostly down is the Start's (collections.md:251–259), and none over a scroller off its
        // top: a gesture belongs to one scroller (layout.md:153–171), so a scroll that reaches the top on the way does
        // not close. Taking the finger over cancels a tile's press (platforms.md:207–208).
        DragHandler {
            property bool closes: false
            property bool scrollsHere: false

            objectName: "drawDown"
            target: null
            acceptedDevices: PointerDevice.TouchScreen
            xAxis.enabled: false
            enabled: active || (!scrollsHere && start.phase === "open" && !start.turning && !line.activeFocus && line.selectedText === "")
            onGrabChanged: (transition, point) => {
                if (transition === PointerDevice.GrabPassive)
                    scrollsHere = start.scrollsDownAt(body.mapFromItem(null, point.scenePressPosition));
                else if (transition === PointerDevice.UngrabPassive || transition === PointerDevice.CancelGrabPassive)
                    scrollsHere = false;
            }
            onActiveChanged: {
                if (active)
                    closes = centroid.scenePosition.y > centroid.scenePressPosition.y && !scrollsHere;
                else if (closes)
                    start.letFingerGoOut();
                if (!active)
                    closes = false;
            }
            onActiveTranslationChanged: {
                if (active && closes)
                    start.followFingerOut(activeTranslation.y);
            }
        }

        WheelHandler {
            enabled: start.wanted && !start.searching
            orientation: Qt.Horizontal
            onWheel: event => start.wheel(event)
        }

        // The place's strip along the top. Its titles are larger than Rekta's, the inactive one at the title size
        // (rekta.css:75), also compact where Rekta takes the facet sizes (rekta.css:1305): both titles stay above
        // the section headings.
        Pivot {
            id: pivot

            objectName: "pivot"
            x: start.stripInset
            width: parent.width - 2 * start.stripInset
            enabled: start.wanted && !start.searching
            level: "nav"
            onGlass: true
            activeToken: Tokens.fontSizeNavActive
            inactiveToken: Tokens.fontSizeTitle
            titles: ["start", "alle apps"]
            placeWidth: start.width
            viewportHeight: start.height
            onSelected: index => start.goToPlace(index)
        }

        // The start place: the strip of its sections' titles and the panorama of the sections below it, as wide as the
        // surface (layout.md:19–44). The sections stand in a fixed order, "läuft" only while a window is open.
        Item {
            id: startPlace

            objectName: "startPlace"
            anchors.fill: parent

            // Sideways at the end of the pivot's row, its text on the titles' baseline; stacked under the pivot at the
            // leading edge, space-m above the strip as between the blocks of a section (rekta.css:1286). What is typed in
            // it goes on in the search's line, so it holds nothing itself.
            SearchField {
                id: searchField

                objectName: "searchField"
                x: panorama.sideways ? start.searchEnd - width : start.stripInset
                y: panorama.sideways ? lineBox.y + lineBox.baselineOffset - baselineOffset : start.placeTop
                width: Math.min(Geometry.searchMaxWidth, start.width - 2 * start.stripInset)
                placeholder: "suchen"
                readOnly: !start.wanted
                onTextChanged: start.searchFrom(text)

                // The field holds no text to move in, and an arrow sideways is not a way to the other place from here.
                Keys.onLeftPressed: event => event.accepted = true
                Keys.onRightPressed: event => event.accepted = true
            }

            Pivot {
                id: strip

                objectName: "sectionStrip"
                onGlass: true
                x: start.stripInset
                y: panorama.sideways ? start.placeTop : searchField.y + searchField.height + Tokens.spaceM
                width: parent.width - 2 * start.stripInset
                enabled: start.wanted
                titles: (start.running.length > 0 ? ["läuft"] : []).concat(["angeheftet", "heute"], start.showRecent ? ["zuletzt"] : [])
                placeWidth: start.width
                viewportHeight: start.height
            }

            Panorama {
                id: panorama

                objectName: "panorama"
                y: strip.y + (stripAside ? 0 : strip.height)
                width: parent.width
                height: parent.height - y
                freeHeight: parent.height - strip.y
                placeWidth: start.width
                viewportHeight: start.height
                sectionStrip: strip
                onPastEnd: forward => {
                    if (forward && start.wanted && !start.searching)
                        pivot.select(1);
                }

                // The sections take Rekta's spaces (layout.md:88–149) and headings in Rekta's group size
                // (rekta.css:77).
                Section {
                    id: runningSection

                    objectName: "running"
                    title: "läuft"
                    sectionWidth: 2 * start.unitStep
                    headingToken: Tokens.fontSizeLead
                    placeWidth: start.width
                    visible: runningModel.count > 0
                    enabled: start.wanted

                    TileGrid {
                        id: runningGrid

                        objectName: "grid"
                        width: parent.width
                        columns: 2
                        placeWidth: start.width
                        viewportHeight: start.height

                        // A tile for each window as long as it is open, so a change moves the tiles it keeps.
                        Repeater {
                            id: runningRepeater

                            model: ListModel {
                                id: runningModel
                            }

                            delegate: PreviewTile {
                                id: runningTile

                                required property string uuid
                                readonly property var shownWindow: start.shownRunning.find(window => window.uuid === uuid) ?? null

                                icon: shownWindow?.icon ?? ""
                                // Its preview streams only while the Start shows, from its opening until it has gone.
                                window: start.shown ? shownWindow : null
                                preview: start.preview
                                hasMenu: start.pinFile !== null
                                onActivated: start.press(runningTile, () => runningTile.shownWindow?.activate())
                                onMenuAsked: at => start.openMenu(runningTile, at, runningTile.shownWindow?.appId ?? "", false)

                                // Taken only while the Start shows: closed, its surface stays mapped, and every title a
                                // window turns over (a terminal's spinner, a player's time) would draw it anew, unseen.
                                Binding on title {
                                    when: start.shown
                                    value: runningTile.shownWindow?.title ?? ""
                                    restoreMode: Binding.RestoreNone
                                }
                            }
                        }
                    }
                }

                Section {
                    id: pinnedSection

                    objectName: "pinned"
                    title: "angeheftet"
                    sectionWidth: start.pinnedUnits * start.unitStep
                    headingToken: Tokens.fontSizeLead
                    placeWidth: start.width
                    enabled: start.wanted

                    TileGrid {
                        id: pinnedGrid

                        objectName: "grid"
                        width: parent.width
                        columns: start.pinnedUnits
                        placeWidth: start.width
                        viewportHeight: start.height
                        visible: pinnedModel.count > 0

                        // A tile for each app as long as it stays pinned, so a change moves the tiles it keeps.
                        Repeater {
                            id: pinnedRepeater

                            model: ListModel {
                                id: pinnedModel
                            }

                            delegate: AppTile {
                                id: appTile

                                required property string appId
                                readonly property var app: start.shownPins.find(pin => pin.id === appId) ?? null

                                name: app?.name ?? ""
                                icon: app?.icon ?? ""
                                glyph: Rules.ownGlyph(appId)
                                unseen: start.unseen[appId] ?? 0
                                line: start.lines[appId] ?? ""
                                columns: app?.columns ?? 1
                                rows: app?.rows ?? 1
                                hasMenu: start.pinFile !== null
                                onActivated: start.press(appTile, () => appTile.app?.launch())
                                onMenuAsked: at => start.openMenu(appTile, at, appTile.appId, true)
                            }
                        }
                    }

                    // Nothing pinned: the sentence and the way to the apps (states.md:12).
                    Empty {
                        objectName: "noPins"
                        width: parent.width
                        visible: pinnedModel.count === 0
                        text: "nichts angeheftet."

                        Button {
                            id: toAllApps

                            objectName: "allApps"
                            text: "alle apps"
                            onClicked: pivot.select(1)
                        }
                    }
                }

                // Always there, empty too, two units wide; a press there leaves forward, as a row of the search does.
                Section {
                    id: todaySection

                    objectName: "today"
                    title: "heute"
                    sectionWidth: 2 * start.unitStep
                    headingToken: Tokens.fontSizeLead
                    placeWidth: start.width
                    enabled: start.wanted

                    Today {
                        id: today

                        board: start.board
                        choice: start.playerChoice
                        windows: start.windows
                        onChosen: start.leave({
                            back: false,
                            pressed: null
                        })
                    }
                }

                // The last section, two units wide; its rows scroll within it. A press opens the file and leaves forward. Off,
                // it is out of the panorama, which counts every section while it is hidden itself.
                Section {
                    id: recentSection

                    objectName: "recent"
                    title: "zuletzt"
                    sectionWidth: 2 * start.unitStep
                    headingToken: Tokens.fontSizeLead
                    placeWidth: start.width
                    parent: start.showRecent ? panorama.sectionParent : null
                    enabled: start.wanted

                    Recent {
                        id: recent

                        active: start.showRecent
                        inSight: start.wanted
                        openUrl: start.openUrl
                        onChosen: start.leave({
                            back: false,
                            pressed: null
                        })
                    }
                }
            }
        }

        // "alle apps": the installed apps A–Z as a panorama under the strip of its sections' titles, as wide as the
        // surface (layout.md:19–44). A section for each initial, as many tile units wide as its apps need in the rows the
        // panorama holds, at most six; short neighbouring letters share one section ("a–c"), a letter with more apps
        // splits into near equal parts (Rules.letterSections). Its tiles are one unit, row by row, and the sections have
        // the start place's spaces and headings.
        // ponytail: a tile for every app, made anew only where a section's apps change; a view that makes only the tiles
        // in sight if hundreds of apps make the Start slow.
        Item {
            id: appsPlace

            objectName: "apps"
            anchors.fill: parent
            visible: false

            Pivot {
                id: appsStrip

                objectName: "appsStrip"
                onGlass: true
                x: start.stripInset
                y: start.placeTop
                width: parent.width - 2 * start.stripInset
                // As high as the start place's strip, which always has a title: a strip without titles is lower, and the
                // rows its sections hold would change as their titles came.
                height: strip.height
                enabled: start.wanted
                titles: start.letterSections.map(part => part.title)
                placeWidth: start.width
                viewportHeight: start.height
            }

            Panorama {
                id: appsPanorama

                objectName: "appsPanorama"
                y: appsStrip.y + (stripAside ? 0 : appsStrip.height)
                width: parent.width
                height: parent.height - y
                freeHeight: parent.height - appsStrip.y
                placeWidth: start.width
                viewportHeight: start.height
                sectionStrip: appsStrip
                // "alle apps" is the last place: only a gesture back past its start goes on, to "start".
                onPastEnd: forward => {
                    if (!forward && start.wanted && !start.searching)
                        pivot.select(0);
                }
            }

            // Loading, the line runs along the region's top; without apps a sentence where the content would start says so
            // (states.md, "Data states"; rekta.css:1017). Both stand where the first section would.
            Item {
                id: appsState

                x: appsPanorama.inset
                y: appsPanorama.y + Tokens.spaceXl
                width: Math.min(start.sixUnits, appsPanorama.width - 2 * appsPanorama.inset)

                BusyLine {
                    objectName: "appsBusy"
                    width: parent.width
                    busy: start.apps === null
                }

                Body {
                    objectName: "noApps"
                    y: Tokens.spaceM
                    width: parent.width
                    visible: start.apps !== null && start.letterSections.length === 0
                    text: "keine apps installiert."
                    color: Tokens.color.textContrastHigh
                }
            }

            // A section of "alle apps": its part of the apps, as wide as its units, with the start place's headings, in Rekta's group size
            // (rekta.css:77). Stacked it is as wide as the panorama, its tiles stretched.
            Component {
                id: letterSection

                Section {
                    id: letterPart

                    // {title, first, count, units} and its apps.
                    required property var part
                    property var partApps: []
                    readonly property ListModel model: ListModel {}

                    function arrange() {
                        letterGrid.order = tiles();
                    }

                    function tiles(): var {
                        return Array.from({
                            length: letterRepeater.count
                        }, (_, k) => letterRepeater.itemAt(k));
                    }

                    title: part.title
                    sectionWidth: part.units * start.unitStep
                    headingToken: Tokens.fontSizeLead
                    placeWidth: start.width
                    enabled: start.wanted

                    TileGrid {
                        id: letterGrid

                        objectName: "grid"
                        width: parent.width
                        columns: letterPart.part.units
                        placeWidth: start.width
                        viewportHeight: start.height

                        // A tile for each app as long as it stays in the section, so a change moves the tiles it keeps.
                        Repeater {
                            id: letterRepeater

                            model: letterPart.model

                            delegate: AppTile {
                                id: letterTile

                                required property string appId
                                required name
                                required icon

                                glyph: Rules.ownGlyph(appId)
                                unseen: start.unseen[appId] ?? 0
                                line: start.lines[appId] ?? ""
                                hasMenu: start.pinFile !== null
                                onActivated: start.press(letterTile, () => start.launchApp(letterTile.appId))
                                onMenuAsked: at => start.openMenu(letterTile, at, letterTile.appId, false)
                            }
                        }
                    }
                }
            }

            // How high a section's heading stands, for the rows below it.
            GroupHeading {
                id: headingMeasure

                visible: false
                sizeToken: Tokens.fontSizeLead
                placeWidth: start.width
                text: "a"
            }
        }

        // The search's title where the pivot stands, as a place's strip is its title (navigation.md, "Pivot"): what was
        // typed, light, and "suche" beside it as an inactive title, on one baseline, space-l apart (rekta.css:285). A
        // title never shrinks (typography.md); one too long for the search is cut at its edge, as the strip is.
        Item {
            id: searchTitle

            objectName: "searchTitle"
            x: pivot.x
            width: start.searchWidth
            height: pivot.height
            visible: false
            clip: true

            // The line box of an active title at the strip's foot, as the pivot's titles stand: it sets the type and
            // the baseline of what was typed.
            NavTitle {
                id: lineBox

                anchors.bottom: parent.bottom
                visible: false
                font.pixelSize: pivot.activeSize
            }

            // What was typed is a line edited as a field is. Its caret is a field's, one pixel in the text's colour
            // (`caret-color: currentColor` on `.rk-input`, rekta.css:462–465; rekta-core field.c:472, :503), as high and
            // blinking as the platform draws it, as on the web. Its selection takes the accent with on-accent text, as any
            // selection does (rekta.css:466; field.c:497–498).
            // ponytail: past the search's edge the caret goes out of sight with the text; cap the width at it and
            // let the line scroll if queries get that long.
            TextInput {
                id: line

                objectName: "typed"
                anchors.baseline: lineBox.baseline
                font: lineBox.font
                color: lineBox.color
                selectionColor: Tokens.color.accent
                selectedTextColor: Tokens.color.textOnAccent
                readOnly: !start.wanted
                activeFocusOnTab: true
                Accessible.name: "suche"

                Keys.onPressed: event => event.accepted = start.editLine(event)
            }

            NavTitle {
                objectName: "suche"
                x: line.width + Tokens.spaceL
                anchors.baseline: lineBox.baseline
                active: false
                onGlass: true
                text: "suche"
                font.pixelSize: pivot.inactiveSize
            }
        }

        // The apps whose name matches, as one row of tiles in the search's grid, space-xl above and below as a section
        // (rekta.css:1284).
        Scroller {
            id: results

            readonly property real ringRoom: Geometry.focusRingOffset + Geometry.focusRingWidth
            objectName: "results"
            x: pivot.x - ringRoom
            y: start.placeTop
            width: start.searchWidth + 2 * ringRoom
            height: start.placeHeight
            visible: false
            enabled: start.wanted
            // The focus ring of a row, outside it, is not clipped at the search's edge.
            leftMargin: ringRoom
            rightMargin: ringRoom
            clip: true
            contentHeight: rowsColumn.y + rowsColumn.height + Tokens.spaceXl
            flickableDirection: Flickable.VerticalFlick

            TileGrid {
                id: hitsGrid

                objectName: "hits"
                y: Tokens.spaceXl
                width: start.searchWidth
                columns: start.searchUnits
                placeWidth: start.width
                viewportHeight: start.height

                Repeater {
                    model: ListModel {
                        id: found
                    }

                    delegate: AppTile {
                        id: hitTile

                        required property string appId
                        required property string label
                        required property string image
                        required property string glyphName
                        required property int index
                        // One of the hits, not one made ahead.
                        required property bool hit

                        visible: hit
                        name: label
                        icon: image
                        glyph: glyphName
                        unseen: start.unseen[appId] ?? 0
                        line: start.lines[appId] ?? ""
                        best: index === 0
                        entered: best && line.activeFocus
                        columns: best ? 2 : 1
                        hasMenu: start.pinFile !== null
                        onActivated: start.press(hitTile, () => start.launchApp(hitTile.appId))
                        onMenuAsked: at => start.openMenu(hitTile, at, hitTile.appId, false)
                    }
                }
            }

            // Below the tiles, the other kinds of hit as rows (palette entries) under their heading, space-l apart; a group
            // without a hit has no heading. Each group stands, shown or not, and keeps the rows it made (makeAhead).
            Column {
                id: rowsColumn

                // The focus ring travels within it (KeyboardHand).
                readonly property bool ringGroup: true

                objectName: "rows"
                y: hitsGrid.y + hitsGrid.height + (start.tilesShown > 0 ? Tokens.spaceL : 0)
                width: start.searchWidth

                Repeater {
                    id: rowSections

                    model: Rules.rowGroupNames

                    delegate: Column {
                        id: group

                        required property string modelData
                        // The rows it shows; its first rows show them, the rest wait hidden.
                        readonly property var rows: start.rowGroups.find(shown => shown.name === group.modelData)?.rows ?? []
                        readonly property alias made: madeRows
                        // Its first rows that have taken the words of the rows it shows.
                        property int worded: 0
                        // Read once here for all its rows (MenuItem.column).
                        readonly property bool menuHasIcons: Array.from(children).some(row => row.hasIcon === true)
                        readonly property bool menuHasCheckWithIcon: Array.from(children).some(row => row.hasIcon === true && row.checkable === true)

                        objectName: group.modelData
                        visible: rows.length > 0
                        width: rowsColumn.width

                        MenuLabel {
                            objectName: "heading"
                            leftPadding: 0
                            rightPadding: 0
                            text: group.modelData
                        }

                        Repeater {
                            id: madeRows

                            model: ListModel {}

                            delegate: SearchRow {
                                id: madeRow

                                required property int index

                                entered: best && line.activeFocus
                                visible: madeRow.index < Math.min(group.worded, group.rows.length)
                                onActivated: start.chooseRow(madeRow.entry)
                            }
                        }
                    }
                }
            }

            PictureIcon {
                id: pictureLoader

                visible: false
            }

            // Without a match, a sentence where the content would start says so, and the ways on follow it as rows
            // (states.md, "Empty"; rekta.css:1017–1018).
            Empty {
                id: noHits

                objectName: "noHits"
                y: Tokens.spaceXl
                width: start.searchWidth
                visible: start.tilesShown === 0 && start.rowGroups.length === 0
                text: `nichts zum hingehen oder ausführen passt zu „${start.query.trim()}“.`

                Column {
                    id: waysOutColumn

                    objectName: "waysOut"
                    width: parent.width

                    Repeater {
                        model: start.waysOut

                        delegate: SearchRow {
                            id: wayOut

                            required property var modelData

                            entry: wayOut.modelData
                            onActivated: start.chooseRow(wayOut.modelData)
                        }
                    }
                }
            }
        }
    }

    // A press outside the menu closes it and goes on to what lies beneath (rekta.js contextMenu(), `outside`).
    MouseArea {
        objectName: "outsideMenu"
        anchors.fill: parent
        z: Tokens.layerFloat
        visible: menu.open
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            menu.close(false);
            mouse.accepted = false;
        }
        onWheel: wheel => wheel.accepted = false
    }

    // Follows the menu's tile through its scrollers. A Connections lets go of a target that is destroyed, where a
    // connect() would have to be undone on an object that may be gone by the time the menu closes.
    Instantiator {
        model: start.menuScrollers

        delegate: Connections {
            required property Flickable modelData

            target: modelData

            function onContentXChanged() {
                start.menuTileMoved();
            }

            function onContentYChanged() {
                start.menuTileMoved();
            }
        }
    }

    // An app tile's context menu (collections.md, "Context menus"): pin or unpin the app, and in "angeheftet" a group
    // of the sizes its tile may take under a hairline, the current one chosen (states.md:218–224); on a running window's
    // tile, "fenster" opens KWin's own menu for the window in its place. It stands in the Start's surface, over
    // everything in it.
    Menu {
        id: menu

        objectName: "menu"
        width: implicitWidth
        height: implicitHeight
        area: Qt.size(start.width, start.height)
        onChosen: item => start.choose(item)
        onOpenChanged: {
            if (open)
                return;
            start.forgetMenuTile();
            // Closed after a pointer choice it would keep the focus and take the next Escape: the Start takes the keys
            // again, no ring shown.
            if (activeFocus)
                start.focusItem.focus = false;
        }
        // Its tile has gone.
        onControlChanged: {
            if (!control)
                close(false);
        }

        MenuItem {
            objectName: "pin"
            text: (start.menuApp?.index ?? -1) >= 0 ? "lösen" : "anheften"
            disabledReason: start.menuBlocked()
        }

        // KWin's own menu for a running window, which stands in place of this one. A fade-back KWin loaded before an
        // update may lack it until the next login; the row then stays and says why (states.md:257–259).
        MenuItem {
            id: windowRow

            objectName: "window"
            text: "fenster"
            opensLevel: true
            disabledReason: start.kwinWindowMenu ? "" : "nach neuer anmeldung"
            visible: start.menuWindow !== null
        }

        MenuSeparator {
            visible: start.menuApp?.sized ?? false
        }

        MenuLabel {
            text: "größe"
            visible: start.menuApp?.sized ?? false
        }

        Repeater {
            model: Rules.pinSizes

            delegate: MenuItem {
                required property var modelData

                objectName: "size"
                kind: "radio"
                text: modelData.name
                visible: start.menuApp?.sized ?? false
                disabledReason: start.menuBlocked()
            }
        }
    }

    InputWatch {}
}
