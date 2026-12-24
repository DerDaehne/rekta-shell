pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import RektaShell.Clipboard
import "ClipWords.js" as ClipWords

// The clipboard history as Rekta's palette (navigation.md, "Go to"; rekta.css:1240–1247; rekta.js palette(), :3002):
// a field over a list that rises from the app bar, centred. The focus stays in the field; typing filters, ↑ ↓ Home End
// move the active row, Enter copies it back and closes, Escape clears the text, then closes, Tab does nothing. The
// entries stand in two groups, "angeheftet" over "zuletzt", newest first, also while filtered. A row's menu (right
// click, long press, the Menu key or Shift+F10) and its two buttons pin and remove it; each change offers undo in a
// toast. It fills the window it is in and a press beside the palette closes it.
// Deviations from Rekta, whose palette is a list of labels: two lines and two buttons to a row, the menu, "verlauf leeren"
// beside the field, Home and End, and no ranking by how well an entry matches.
FocusScope {
    id: clips

    required property ClipboardHistory history
    // Where its own toasts end, in its x: as the shell's do.
    property alias toastEdge: toasts.trailingEdge
    // The removals its open toast can undo, in their order.
    property var removals: []
    // What is still to be said once it has gone, for the shell's toaster: {text, options}, or null.
    property var parting: null
    // It ended with an entry copied back.
    property bool endedCopied: false
    // The name of the program an entry comes from, by its desktop ID; "" for none.
    property var programName: id => id
    property var locale: Qt.locale()
    // The wall clock, replaceable for tests.
    property var clock: () => new Date()
    property var now: clock()

    readonly property bool open: surface.open
    readonly property string query: input.text.trim()
    // Every entry in the model's order: {key, kind, preview, program, time, lines, pinned}.
    property var entries: []
    // The keys of those that match, in their order: the options the keys move over. Set by refilter() only, so nobody
    // reads it from before a letter.
    property var shown: []
    // The option the keys are on, -1 for none.
    property int activeKey: -1
    readonly property bool pinnedShown: entries.some(entry => entry.pinned && shown.includes(entry.key))
    readonly property bool recentShown: entries.some(entry => !entry.pinned && shown.includes(entry.key))
    // Why nothing more can be pinned, or "".
    readonly property string pinLimit: entries.filter(entry => entry.pinned).length >= history.maxPinned ? `höchstens ${history.maxPinned}` : ""
    // off | unavailable | empty | nomatch | ""
    readonly property string empty: {
        if (!history.enabled)
            return "off";
        if (history.watcher.unavailableReason !== "")
            return "unavailable";
        if (entries.length === 0)
            return "empty";
        return shown.length === 0 ? "nomatch" : "";
    }
    // Without a history there is nothing to search.
    readonly property bool searches: empty !== "off" && empty !== "unavailable"
    readonly property real entryHeight: Math.max(Tokens.controlHeight, 2 * Tokens.spaceS + Math.ceil(Tokens.fontSizeS * Tokens.lineHeightCompact + Tokens.fontSizeXxs * Tokens.lineHeightBody))
    // Where the pointer last was in the window; null until it is seen.
    property var pointer: null
    // Rows come and go without motion: while filtering, as Rekta's list is written anew, and as the palette opens.
    property bool still: true

    // It has gone.
    signal closed
    signal settingsAsked
    // The words just said to the screen reader.
    signal announced(string words)

    function matches(entry: var): bool {
        if (query === "")
            return true;
        if (entry.line === undefined)
            entry.line = Match.wordLine(`${entry.preview} ${entry.program}`);
        return Match.scoreLine("", entry.line, query) > 0;
    }

    function readEntry(index: int): var {
        const at = history.index(index, 0);
        const read = role => history.data(at, role);
        return {
            key: Number(read(ClipboardHistory.IdRole)),
            kind: read(ClipboardHistory.KindRole),
            preview: read(ClipboardHistory.PreviewRole) || ClipWords.kindWord(read(ClipboardHistory.KindRole)),
            program: programName(read(ClipboardHistory.ApplicationRole)),
            time: read(ClipboardHistory.TimeRole),
            lines: read(ClipboardHistory.LinesRole),
            pinned: read(ClipboardHistory.PinnedRole)
        };
    }

    function entryOf(key: int): var {
        return entries.find(entry => entry.key === key) ?? null;
    }

    function refilter() {
        shown = entries.filter(entry => matches(entry)).map(entry => entry.key);
    }

    // Reads the history anew. The active option stays with its entry; once that has gone it is the next one, else the
    // one before, else none.
    function sync() {
        const before = shown;
        entries = Array.from({ length: history.count }, (_, index) => readEntry(index));
        refilter();
        list.follow(rowKeys());
        if (shown.includes(activeKey))
            return;
        const at = before.indexOf(activeKey);
        const near = at < 0 ? [] : [...before.slice(at + 1), ...before.slice(0, at).reverse()];
        mark(near.find(key => shown.includes(key)) ?? shown[0] ?? -1);
    }

    // The history has changed.
    function follow() {
        if (open)
            sync();
    }

    // The keys of the list's rows with the two groups' labels before their first entry.
    function rowKeys(): var {
        const pinned = entries.filter(entry => entry.pinned).map(entry => entry.key);
        const recent = entries.filter(entry => !entry.pinned).map(entry => entry.key);
        return [...(pinned.length > 0 ? [list.pinnedLabel, ...pinned] : []), ...(recent.length > 0 ? [list.recentLabel, ...recent] : [])];
    }

    function mark(key: int) {
        if (key === activeKey)
            return;
        activeKey = key;
        Qt.callLater(tellActive);
    }

    // A pointer that moves leads to the row it is over; one that lies still while the rows move under it does not.
    function point(key: int, at: point) {
        const moved = pointer !== null && (at.x !== pointer.x || at.y !== pointer.y);
        pointer = at;
        if (moved)
            mark(key);
    }

    // Qt has no active descendant and the focus stays in the field, so the active option is said instead.
    function tellActive() {
        const entry = entryOf(activeKey);
        if (!entry || !open)
            return;
        list.reveal(activeKey);
        say(ClipWords.spoken(entry, timeOf(entry)));
    }

    function say(words: string) {
        Accessible.announce(words, Accessible.Polite);
        announced(words);
    }

    function timeOf(entry: var): string {
        return Calendar.ago(entry.time, now, locale);
    }

    function step(by: int) {
        const count = shown.length;
        if (count > 0)
            mark(shown[(shown.indexOf(activeKey) + by + count) % count]);
    }

    function show() {
        parting = null;
        now = clock();
        activeKey = -1;
        sync();
        list.forceLayout();
        still = false;
        surface.open = true;
        if (searches)
            input.forceActiveFocus();
        else if (enableButton.visible)
            enableButton.forceActiveFocus();
        else
            surface.forceActiveFocus();
        if (empty !== "")
            say(emptyWords.text);
    }

    function close() {
        end(false);
    }

    function end(copied: bool) {
        if (!open)
            return;
        surface.open = false;
        parting = copied ? null : handOverUndo();
        endedCopied = copied;
        toasts.dismiss();
        closed();
    }

    // An undo still offered stays on offer once the palette's own toasts have gone with it.
    function handOverUndo(): var {
        const toast = toasts.open;
        if (!toast?.undoAction)
            return null;
        const onEnd = toast.endHandler;
        // The offer goes on, so the end of this toast is not its end.
        toast.endHandler = null;
        return {
            text: toast.text,
            options: {
                key: toast.key,
                undo: toast.undoAction,
                onEnd: onEnd,
                windowMs: toast.timeLeft()
            }
        };
    }

    // The toast says that it was copied, never what.
    function copy(key: int) {
        if (history.copyBack(key))
            end(true);
    }

    function tell(text: string, undo: var) {
        toasts.show(text, {
            undo: undo
        });
    }

    // Another removal joins the toast that stands for one, and its undo brings back all of them.
    function remove(key: int) {
        const removal = history.remove(key);
        // The entry had gone already.
        if (removal === 0)
            return;
        const joins = removals.length > 0 && toasts.open?.key === ClipWords.removalToast(history, removals).key;
        removals = [...(joins ? removals : []), removal];
        toasts.show(ClipWords.removedWords(removals), ClipWords.removalToast(history, removals));
    }

    function togglePin(key: int) {
        const entry = entryOf(key);
        if (entry?.pinned) {
            history.unpin(key);
            tell("eintrag gelöst", ClipWords.undoUnpin(history, key));
        } else if (history.pin(key)) {
            tell("eintrag angeheftet", ClipWords.undoPin(history, key));
        }
    }

    function clearAll() {
        toasts.show("verlauf geleert", ClipWords.removalToast(history, [history.clear()]));
    }

    function openMenu(key: int, at: point) {
        mark(key);
        menu.close(false);
        menu.openAt(0);
        const place = Placement.at(at, menu.measured(), Qt.size(width, height));
        menu.x = place.x;
        menu.y = place.y;
        menu.side = place.side;
    }

    // By the keyboard the menu stands below the row, as a context menu does (rekta.js contextMenu()).
    function openMenuByKey() {
        const row = list.rowOf(activeKey);
        if (row)
            openMenu(activeKey, row.mapToItem(clips, Geometry.contextMenuAtX, Geometry.contextMenuAtY));
    }

    function clearOrClose() {
        if (input.text !== "")
            input.text = "";
        else
            close();
    }

    // An open undo toast takes Ctrl+Z before the field undoes its own typing: its own first, then the shell's.
    function passUndo(event: var): bool {
        return toasts.isUndoKey(event) && (toasts.undoOnCtrlZ(event) || KeyLayers.dispatch(event, input));
    }

    function handleKey(event: var): bool {
        switch (event.key) {
        case Qt.Key_Down:
            step(1);
            return true;
        case Qt.Key_Up:
            step(-1);
            return true;
        case Qt.Key_Home:
            mark(shown[0] ?? -1);
            return true;
        case Qt.Key_End:
            mark(shown[shown.length - 1] ?? -1);
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            // A held key copies once.
            if (!event.isAutoRepeat)
                copy(activeKey);
            return true;
        case Qt.Key_Escape:
            clearOrClose();
            return true;
        case Qt.Key_Tab:
        case Qt.Key_Backtab:
            return true;
        case Qt.Key_Menu:
            openMenuByKey();
            return true;
        case Qt.Key_F10:
            if (event.modifiers & Qt.ShiftModifier)
                openMenuByKey();
            return true;
        }
        return passUndo(event);
    }

    onQueryChanged: {
        still = true;
        refilter();
        activeKey = -1;
        mark(shown[0] ?? -1);
        list.forceLayout();
        still = false;
        if (empty === "nomatch")
            Qt.callLater(() => say(emptyWords.text));
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            event.accepted = true;
            close();
            return;
        }
        KeyLayers.dispatch(event, Window.activeFocusItem);
    }

    Connections {
        target: clips.history
        // Going, it reads nothing more: that would only hold the keyboard back.
        enabled: clips.open

        function onRowsInserted() {
            Qt.callLater(clips.follow);
        }
        function onRowsRemoved() {
            Qt.callLater(clips.follow);
        }
        function onRowsMoved() {
            Qt.callLater(clips.follow);
        }
        function onDataChanged() {
            Qt.callLater(clips.follow);
        }
        function onModelReset() {
            Qt.callLater(clips.follow);
        }
    }

    Timer {
        interval: Calendar.untilNextMinute(clips.now)
        running: clips.open
        repeat: true
        onTriggered: clips.now = clips.clock()
    }

    // A press beside it closes it and reaches nothing below.
    MouseArea {
        objectName: "outside"
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: clips.close()
    }

    FloatSurface {
        id: surface

        readonly property real most: Math.max(0, Math.min(Geometry.paletteMaxHeight, Geometry.paletteMaxHeightShare * clips.height, clips.height - Tokens.appbarHeight - Tokens.spaceS - Tokens.spaceM))
        readonly property real inner: (head.visible ? head.height : 0) + body.wanted

        objectName: "surface"
        width: Math.min(Geometry.paletteWidth, clips.width - 2 * Tokens.spaceM)
        height: Math.min(most, inner + 2 * border.width)
        x: Math.round((clips.width - width) / 2)
        y: clips.height - Tokens.appbarHeight - Tokens.spaceS - height
        side: "above"
        padding: 0
        Accessible.role: Accessible.Dialog
        Accessible.name: "zwischenablage"

        // Holds a press on the palette itself.
        MouseArea {
            width: parent.width
            height: surface.height - 2 * surface.border.width

            Item {
                id: head

                width: parent.width
                height: Tokens.controlHeight + Tokens.spaceS
                visible: clips.searches

                TextInput {
                    id: input

                    objectName: "input"
                    width: clearButton.visible ? clearButton.x : parent.width
                    height: parent.height
                    leftPadding: Tokens.spaceM
                    rightPadding: Tokens.spaceM
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    font.family: Tokens.fontSans
                    font.features: Typeface.features
                    font.pixelSize: Tokens.fontSizeS
                    color: Tokens.color.textPrimary
                    selectionColor: Tokens.color.accent
                    selectedTextColor: Tokens.color.textOnAccent
                    Accessible.role: Accessible.EditableText
                    Accessible.name: placeholder.text
                    Keys.onPressed: event => event.accepted = clips.handleKey(event)

                    Text {
                        id: placeholder

                        objectName: "placeholder"
                        anchors.fill: parent
                        leftPadding: input.leftPadding
                        rightPadding: input.rightPadding
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        visible: input.text === ""
                        text: "zwischenablage durchsuchen"
                        font: input.font
                        color: Tokens.color.textContrastMedium
                    }

                    // Where a key led, the active option carries the ring instead (rekta.css:1244).
                    FocusRing {
                        objectName: "fieldRing"
                        shown: input.activeFocus && (clips.activeKey < 0 || !KeyboardHand.leads)
                        caret: true
                        offset: -Geometry.focusRingInsetInRow
                    }
                }

                Button {
                    id: clearButton

                    objectName: "clear"
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spaceS
                    anchors.verticalCenter: parent.verticalCenter
                    variant: "quiet"
                    text: "verlauf leeren"
                    visible: clips.entries.some(entry => !entry.pinned)
                    activeFocusOnTab: false
                    onClicked: clips.clearAll()
                }
            }

            Item {
                id: body

                readonly property real wanted: clips.empty !== "" ? emptyState.height : list.contentHeight

                y: head.visible ? head.height : 0
                width: parent.width
                height: parent.height - y

                Column {
                    id: emptyState

                    x: Tokens.spaceM
                    width: parent.width - 2 * Tokens.spaceM
                    visible: clips.empty !== ""
                    bottomPadding: hint.visible ? Tokens.spaceM : 0

                    Empty {
                        id: emptyWords

                        objectName: "empty"
                        width: parent.width
                        failed: clips.empty === "unavailable"
                        text: {
                            switch (clips.empty) {
                            case "off":
                                return "Der Verlauf ist aus.";
                            case "unavailable":
                                return "Dieser Compositor erlaubt der Shell keinen Zugriff auf die Zwischenablage.";
                            case "nomatch":
                                return `Nichts im Verlauf passt zu „${clips.query}“.`;
                            }
                            return "Noch nichts kopiert.";
                        }

                        Button {
                            id: enableButton

                            objectName: "enable"
                            text: "in den einstellungen einschalten"
                            visible: clips.empty === "off"
                            onClicked: {
                                clips.close();
                                clips.settingsAsked();
                            }
                        }
                    }

                    Hint {
                        id: hint

                        objectName: "hint"
                        width: parent.width
                        visible: clips.empty === "empty"
                        text: "Passwörter aus Passwortmanagern werden nie gespeichert."
                    }
                }

                ClipList {
                    id: list

                    objectName: "list"
                    anchors.fill: parent
                    visible: clips.empty === ""
                    host: clips
                }
            }
        }
    }

    Menu {
        id: menu

        objectName: "menu"
        control: input
        // Tab in the menu ends in the field too: it is the palette's one stop.
        onOpenChanged: {
            if (!open && clips.open)
                Qt.callLater(() => input.forceActiveFocus());
        }
        onChosen: item => {
            if (item === pinItem)
                clips.togglePin(clips.activeKey);
            else if (item === removeItem)
                clips.remove(clips.activeKey);
            else
                clips.clearAll();
        }

        MenuItem {
            id: pinItem

            readonly property bool pinned: clips.entryOf(clips.activeKey)?.pinned ?? false

            objectName: "pinItem"
            text: pinned ? "lösen" : "anheften"
            disabledReason: pinned ? "" : clips.pinLimit
        }

        MenuItem {
            id: removeItem

            objectName: "removeItem"
            text: "entfernen"
        }

        // The keyboard's way to the button beside the field, as Tab stays in the field.
        MenuSeparator {
            visible: clearItem.visible
        }

        MenuItem {
            id: clearItem

            objectName: "clearItem"
            text: "verlauf leeren"
            visible: clearButton.visible
        }
    }

    // A toast rises from the top of the bar: below that edge it does not show.
    Item {
        width: clips.width
        height: clips.height - Tokens.appbarHeight
        z: Tokens.layerToast
        clip: true

        Toaster {
            id: toasts

            objectName: "toasts"
            undoWord: "rückgängig"
            dismissWord: "entfernen"
            width: parent.width
            height: implicitHeight
            y: parent.height - height
        }
    }

    InputWatch {}
}
