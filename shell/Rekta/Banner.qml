pragma ComponentBehavior: Bound
import QtQuick
import "Status.js" as Status

// The status banner (behaviour.md `banner()`; rekta.css:1402–1431): one lasting system state at a time, the most severe
// that is on, across the top on its status fill; the neutral state stands on surface, which parts it from the page. The state's
// word stands large and light in a column one tile-unit wide, the time it started under it, so the sentence starts on
// tile column 2; a remedy may follow. Word, sentence and remedy share a first baseline. A new state fades in 8px once,
// the place below moving with it, then holds still; a new sentence is written in place. A state that ends is an event:
// the toaster says so once the banner has gone. A state marked `hideable` (never a halt) takes a quiet × after the
// remedy: pressed, the banner leaves as when the state ends, the state stays on and the host's status word keeps saying
// it until it ends; a new start of it shows the banner again. The host puts it in flow at the top of its place, full bleed.
// ponytail: the sideways layout only (desktop screens); the compact one from rekta.css:1572–1577 comes with a phone-
// sized host.
Item {
    id: banner

    // { name: { word, status, alert, text, action, since, until, on, off, hideable } }. `alert: true` only for a halt;
    // `since` is the word before the time, `until` a known end in its place; `on` and `off` are the toasts for a state
    // that starts or ends while another holds the banner, or that ends; `hideable: true` lets the person hide it.
    property var bannerStates: ({})
    // Most severe first.
    property var order: Object.keys(bannerStates)
    property Toaster toaster: null
    // remedy(name) runs the shown state's remedy; without it, the remedy turns the state off.
    property var remedy: null
    // The words around the states, replaceable like the toaster's undoWord (Rekta's strings.de.js: since, bannerStill).
    property string sinceWord: "since"
    property var stillText: (event, word) => `${event}. The banner keeps showing “${word}” until that ends.`
    // The × is named and tipped with the first (strings.de.js: hide); the second is said politely once the banner has
    // gone (bannerHidden).
    property string hideWord: "hide"
    property var hiddenText: word => `${word} hidden. The status word keeps showing it until it ends.`
    // The width of the place it spans; the word's fluid size follows it.
    property real placeWidth: Window.width

    // The state that holds the banner, or "" for none. Set by set(), never from outside.
    property string shown: ""
    // What the banner shows; it keeps showing it while it leaves.
    property string status: ""
    property bool alert: false
    property string word
    property string timeLine
    property string sentence
    property string actionLabel
    // Why the remedy cannot act now ("" when it can): Rekta's disable(control, reason).
    property string actionReason
    readonly property string spoken: [word, timeLine, sentence].filter(part => part !== "").join(" ")
    // The app bar follows the banner (behaviour.md, `data-rk-state`): halted for an error, paused for a warning.
    readonly property string appbarState: status === "error" ? "halted" : status === "warning" ? "paused" : ""
    // The live word of the app bar: the state's word while one holds the banner.
    readonly property string liveWord: shown !== "" ? word : "live"
    // On a status fill only the primary text colour clears AA; Status.secondaryInk() reads this (rekta.css:95).
    readonly property bool statusFill: status !== ""
    // From the end of the last state until the room it took has closed.
    property bool leaving: false

    property var turnedOn: ({})
    property var started: ({})
    // A new sentence for a state that is on, written by update().
    property var sentences: ({})
    // Where focus goes when the banner leaves with it.
    property Item setBy: null
    // The state whose end cleared the banner; the toaster reports it once the banner has gone.
    property string ended: ""
    // The hidden state whose going leaves the banner clear: it is said politely that it was hidden, in place of a toast.
    property string leftHidden: ""
    property var hiddenStates: ({})

    // Runs from 0 to 1 as a state comes in, and back to 0 as the banner leaves.
    property alias entry: passage.entry
    // Its room opens and closes as a glide of its own (motion.md:132; rekta.css:1412): from the height it had, `room`
    // of the way on.
    property bool takesRoom: false
    property real heightFrom: 0
    property real room: 1

    readonly property real padX: Tokens.spaceXl
    readonly property real padY: Tokens.spaceM
    // `.rk-banner-live { flex: 1 1 calc(3 × tile-unit + 2 × space-s) }`: below that the remedy takes a line of its own.
    readonly property real liveBasis: 3 * Tokens.tileUnit + 2 * Tokens.spaceS
    readonly property bool hasRemedy: actionLabel !== ""
    // The words the app bar says now, or null where the host keeps no such list: a state can be hidden only while the bar
    // says its word (states.md, "A lasting state"), so a word counted in "+N" offers no ×.
    property var barWords: null
    // Whether the shown state may be hidden at all: only a state marked hideable, never an alert.
    property bool hideOffered: false
    readonly property bool hideable: hideOffered && (barWords === null || barWords.includes(word))
    readonly property bool hasActions: hasRemedy || hideable
    readonly property real actionsWidth: (hasRemedy ? remedyButton.width : 0) + (hasRemedy && hideable ? Tokens.spaceS : 0) + (hideable ? hideButton.width : 0)
    readonly property real actionsHeight: Math.max(hasRemedy ? remedyButton.height : 0, hideable ? hideButton.height : 0)
    readonly property real actionsBaseline: hasRemedy ? remedyButton.baselineOffset : hideButton.baselineOffset
    readonly property bool remedyBeside: hasActions && width - 2 * padX - Tokens.spaceL - actionsWidth >= liveBasis
    readonly property real liveWidth: width - 2 * padX - (remedyBeside ? Tokens.spaceL + actionsWidth : 0)
    readonly property real headWidth: Math.max(Tokens.tileUnit, wordText.implicitWidth, timeText.implicitWidth)
    // `.rk-banner-msg { flex: 1 1 calc(2 × tile-unit + space-s); max-width: calc(4 × tile-unit + 3 × space-s) }`
    readonly property real sentenceBasis: 2 * Tokens.tileUnit + Tokens.spaceS
    readonly property real sentenceMax: 4 * Tokens.tileUnit + 3 * Tokens.spaceS
    readonly property bool sentenceBeside: liveWidth - headWidth - Tokens.spaceS >= sentenceBasis
    // The first line's baseline, from the top of the content.
    readonly property real firstBaseline: Math.max(wordText.baselineOffset, sentenceBeside ? sentenceText.baselineOffset : 0, remedyBeside ? actionsBaseline : 0)
    readonly property real headHeight: wordText.height + (timeLine !== "" ? Tokens.spaceXs + timeText.height : 0)
    readonly property real headBottom: firstBaseline - wordText.baselineOffset + headHeight
    readonly property real sentenceTop: sentenceBeside ? firstBaseline - sentenceText.baselineOffset : headBottom + Tokens.spaceS
    readonly property real liveBottom: Math.max(headBottom, sentenceTop + sentenceText.height)
    readonly property real remedyTop: remedyBeside ? firstBaseline - actionsBaseline : liveBottom + Tokens.spaceM
    readonly property real contentHeight: 2 * padY + Math.max(liveBottom, hasActions ? remedyTop + actionsHeight : 0)

    // What was said politely when a hidden state's banner had gone.
    signal hiddenAnnounced(string words)

    function set(name: string, on: bool, options: var) {
        const o = Object.assign({ from: null, since: undefined, text: undefined }, options);
        known(name);
        if (!!turnedOn[name] === on) {
            if (on && o.text !== undefined)
                update(name, o.text);
            return;
        }
        if (o.text !== undefined)
            sentences[name] = o.text;
        turnedOn[name] = on;
        hiddenStates[name] = false;
        if (on)
            started[name] = startOf(o.since);
        sync(name, o.from);
    }

    function toggle(name: string, options: var) {
        set(name, !isOn(name), options);
    }

    function isOn(name: string): bool {
        return !!turnedOn[name];
    }

    function isHidden(name: string): bool {
        return !!hiddenStates[name];
    }

    // The × of the shown state: it stays on, and the banner shows the most severe state that is on and not hidden.
    function hide() {
        if (shown === "" || !hideable)
            return;
        hiddenStates[shown] = true;
        sync("", null);
    }

    // A state that is on gets a new sentence (a figure that changes) and the reason its remedy cannot act, if it has
    // one: written in place, not announced again; its start stays.
    function update(name: string, text: string) {
        known(name);
        sentences[name] = text;
        if (shown !== name)
            return;
        sentence = text;
        actionReason = bannerStates[name].reason ?? "";
    }

    function known(name: string) {
        if (!(name in bannerStates))
            throw new Error(`unknown banner state ${name}`);
    }

    // The start is now, the one given, or unknown (false): then there is no time line rather than a wrong one.
    function startOf(since: var): var {
        if (since === false || since === null)
            return null;
        const start = since === undefined ? new Date() : new Date(since);
        return isNaN(start) ? null : start;
    }

    function textOf(name: string): string {
        return sentences[name] ?? bannerStates[name].text ?? "";
    }

    function wordOf(name: string): string {
        return bannerStates[name].word || name;
    }

    // "since 14:05", with the day when it started on another day; `until` in place of the start for a known end.
    function timeLineOf(name: string): string {
        const s = bannerStates[name];
        const since = s.since || sinceWord;
        if (s.until)
            return `${since} ${s.until}`;
        const start = started[name];
        if (!start)
            return "";
        const today = start.toDateString() === new Date().toDateString();
        return `${since} ${today ? start.toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : start.toLocaleString(Qt.locale(), Locale.ShortFormat)}`;
    }

    function sync(changed: string, from: Item) {
        const name = order.find(n => turnedOn[n] && !hiddenStates[n]) ?? "";
        if (name === shown) {
            if (changed !== "" && toaster)
                toaster.show(name === "" ? bannerStates[changed].off : stillText(eventOf(changed), wordOf(name)), { key: "state" });
            return;
        }
        const before = shown;
        // Leaving before no state holds it, so that it never hides for a moment and takes its height anew without its width.
        if (name === "")
            leaving = true;
        shown = name;
        if (from)
            setBy = from;
        if (name === "") {
            clear(changed, before);
            return;
        }
        showState(name);
        if (before !== "" && changed !== "" && !turnedOn[changed] && toaster)
            toaster.show(bannerStates[changed].off, { key: "state" });
    }

    // What happened to a state while another holds the banner: its `on` text, or the first sentence of its `off`.
    function eventOf(name: string): string {
        return turnedOn[name] ? bannerStates[name].on : bannerStates[name].off.split(".")[0];
    }

    function showState(name: string) {
        const s = bannerStates[name];
        if (!leaving)
            entry = 0;
        leaving = false;
        glideRoom(true);
        hideOffered = s.alert !== true && s.hideable === true;
        status = s.status ?? "";
        alert = s.alert === true;
        word = wordOf(name);
        timeLine = timeLineOf(name);
        sentence = textOf(name);
        actionLabel = s.action ?? "";
        actionReason = s.reason ?? "";
        passage.arrive();
        live.Accessible.announce(spoken, alert ? Accessible.Assertive : Accessible.Polite);
    }

    function clear(changed: string, before: string) {
        ended = changed;
        leftHidden = turnedOn[before] && hiddenStates[before] ? before : "";
        if (holdsFocus())
            setBy?.forceActiveFocus();
        passage.leave();
        glideRoom(false);
    }

    function glideRoom(opens: bool) {
        heightFrom = height;
        room = 0;
        takesRoom = opens;
        roomGlide.restart();
    }

    // The banner has gone, its room closed: an ending state is reported now.
    function cleared() {
        leaving = false;
        status = "";
        if (leftHidden !== "") {
            const words = hiddenText(wordOf(leftHidden));
            leftHidden = "";
            live.Accessible.announce(words, Accessible.Polite);
            hiddenAnnounced(words);
        } else if (toaster && ended !== "")
            toaster.show(bannerStates[ended].off, { key: "state" });
    }

    function holdsFocus(): bool {
        for (let item = Window.activeFocusItem; item; item = item.parent) {
            if (item === banner)
                return true;
        }
        return false;
    }

    function runRemedy() {
        if (remedy)
            remedy(shown);
        else
            set(shown, false, {});
    }

    // The × that goes from under the focus while the banner stays (another state took it, or the bar stopped saying the
    // word) sends the focus back as the banner's going does.
    onHideableChanged: {
        if (!hideable && hideButton.activeFocus)
            setBy?.forceActiveFocus();
    }

    implicitHeight: heightFrom + ((takesRoom ? contentHeight : 0) - heightFrom) * room
    visible: shown !== "" || leaving
    clip: true
    // The whole banner fades and moves, its fill too (rekta.css:1410, :1426); the place below follows only its height.
    opacity: entry
    transform: Translate {
        y: -(1 - banner.entry) * Geometry.bannerShift
    }
    z: Tokens.layerBanner

    Passage {
        id: passage

        objectName: "passage"
        entry: 0
        arriveTime: Tokens.durationModerate
    }

    NumberAnimation {
        id: roomGlide

        objectName: "roomGlide"
        target: banner
        property: "room"
        from: 0
        to: 1
        duration: Tokens.durationModerate
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeBase
        onFinished: {
            if (banner.leaving)
                banner.cleared();
        }
    }

    Rectangle {
        objectName: "fill"
        anchors.fill: parent
        color: Status.tileFill(banner.status, Tokens.color, Tokens.color.surface)
    }

    Item {
        id: content

        width: banner.width
        height: banner.contentHeight

        Item {
            id: live

            objectName: "live"
            x: banner.padX
            y: banner.padY
            width: banner.liveWidth
            height: banner.liveBottom
            Accessible.role: banner.alert ? Accessible.AlertMessage : Accessible.Notification
            Accessible.name: banner.spoken

            Item {
                y: banner.firstBaseline - wordText.baselineOffset
                width: banner.headWidth
                height: banner.headHeight

                BannerWord {
                    id: wordText

                    objectName: "word"
                    text: banner.word
                    placeWidth: banner.placeWidth
                }

                TextRole {
                    id: timeText

                    objectName: "time"
                    y: wordText.height + Tokens.spaceXs
                    visible: text !== ""
                    text: banner.timeLine
                    font.pixelSize: Tokens.fontSizeXs
                    font.features: Typeface.tabular
                    color: Tokens.color.textPrimary
                }
            }

            Body {
                id: sentenceText

                objectName: "sentence"
                x: banner.sentenceBeside ? banner.headWidth + Tokens.spaceS : 0
                y: banner.sentenceTop
                width: Math.min(banner.sentenceMax, banner.liveWidth - x)
                text: banner.sentence
            }
        }

        Button {
            id: remedyButton

            objectName: "remedy"
            x: banner.remedyBeside ? banner.width - banner.padX - banner.actionsWidth : banner.padX
            y: banner.padY + banner.remedyTop
            visible: banner.hasRemedy
            text: banner.actionLabel
            disabledReason: banner.actionReason
            onClicked: banner.runRemedy()
        }

        IconButton {
            id: hideButton

            objectName: "hide"
            x: remedyButton.x + (banner.hasRemedy ? remedyButton.width + Tokens.spaceS : 0)
            y: banner.padY + banner.remedyTop
            visible: banner.hideable
            icon: "close"
            label: banner.hideWord
            variant: "quiet"
            onClicked: banner.hide()
        }
    }
}
