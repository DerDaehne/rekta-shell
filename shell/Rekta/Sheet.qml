import QtQuick

// A sheet (states.md, "Layers"; forms.md, "A form in a sheet"; behaviour.md, `sheet()`; rekta.css:1099–1160): a short
// question hanging from the top edge over the shading, while everything behind stays where it was. It comes 16px down
// with a fade over duration-short and leaves the way it came in 0.8 × that (motion.md, "Sheets"). It holds the focus
// while it is open and gives it back once it has gone. Escape (a key layer), the shading and its close button are
// close requests: while `dirty` it asks first, in its own place. The host lays it over its whole surface, above the
// toasts, has what lies behind blurred (rekta.css:1107) and routes keys to KeyLayers.
Item {
    id: sheet

    property string kicker
    property string title
    // Unsaved input: a close request asks before it goes.
    property bool dirty: false
    // The visible way out of a sheet without a safe answer of its own, at its top corner.
    property bool closeButton: true
    // What takes the focus as it opens; by default the first control in it.
    property Item initialFocus
    // Where the focus goes back once it has gone; by default what had the focus as it opened. A host that shows the
    // sheet in a window of its own names the control that opened it.
    property Item opener
    // The question that takes the sheet's place before unsaved input goes.
    property string askKicker: "unsaved"
    property string askTitle: "Discard what you entered?"
    property string keepWord: "keep editing"
    property string discardWord: "discard changes"
    // Set by show(), request() and close(): open from show() until it has gone, asking while the question shows.
    property bool open: false
    property bool asking: false
    // Runs from 0 to 1 as it comes in, and back to 0 as it leaves; the shading comes and goes with it (rekta.css:1108–1109,
    // rekta.js:1888–1893).
    property real entry: 1
    // Set by a host that has KWin blur what lies behind and shows its whole surface by surfaceOpacity. The sheet then
    // shows by that once more, so shading and sheet show by entry, and so does KWin's blur, which goes with the square
    // of the surface's opacity: shading and blur fade as one (rekta.css:1107–1108).
    property bool surfaceFades: false
    readonly property real surfaceOpacity: surfaceFades ? Math.sqrt(entry) : 1
    readonly property real shift: -(1 - entry) * Geometry.sheetShift
    readonly property bool sideways: Prefs.sizeClass(width, height) === "sideways"
    default property alias content: form.data

    // It has gone, with the answer that closed it ("cancel" for a close request).
    signal closed(string answer)

    function show() {
        if (open)
            return;
        memo.focused = opener ?? Window.activeFocusItem;
        memo.lastFocus = null;
        open = true;
        KeyLayers.opened(sheet);
        comingIn.restart();
        (initialFocus ?? startGuard.nextItemInFocusChain(true)).forceActiveFocus();
    }

    // Escape, the shading, the close button or a cancel answer: while dirty it asks first, and while it asks, a close
    // request means keep editing.
    function request(answer: string) {
        if (!open)
            return;
        // While it leaves, a request only ends the leaving at once (rekta.js:1928).
        if (going.running)
            leave(memo.answer);
        else if (asking)
            keepEditing();
        else if (dirty)
            askFirst(answer);
        else
            leave(answer);
    }

    // The app's own decision, a save or an answer: it leaves without asking.
    function close(answer: string) {
        if (open)
            leave(answer);
    }

    function askFirst(answer: string) {
        memo.answer = answer;
        memo.beforeAsking = Window.activeFocusItem;
        asking = true;
        keep.forceActiveFocus();
    }

    function keepEditing() {
        asking = false;
        memo.beforeAsking?.forceActiveFocus();
    }

    // It leaves the way it came, and its answer counts once it has gone. The answer stands as it starts to leave: a
    // close while it leaves only ends the leaving at once (rekta.js:1878–1879, :1884).
    function leave(answer: string) {
        asking = false;
        if (going.running) {
            going.stop();
            gone();
            return;
        }
        memo.answer = answer;
        comingIn.stop();
        going.start();
    }

    function gone() {
        open = false;
        asking = false;
        KeyLayers.closed(sheet);
        // The focus goes back only to something that still shows (rekta.js:2972).
        if (memo.focused?.visible)
            memo.focused.forceActiveFocus();
        closed(memo.answer);
    }

    function holds(item: Item): bool {
        for (let inside = item; inside; inside = inside.parent) {
            if (inside === panel)
                return true;
        }
        return false;
    }

    visible: open
    opacity: surfaceOpacity

    // Below a tip (45), as a floating surface (behaviour.md, `keys.on`): Escape is a close request.
    Component.onCompleted: memo.offLayer = KeyLayers.on(40, (event, focusItem) => {
        if (!sheet.open || event.key !== Qt.Key_Escape || !sheet.holds(focusItem))
            return false;
        sheet.request("cancel");
        return true;
    })
    Component.onDestruction: {
        memo.offLayer();
        KeyLayers.closed(sheet);
    }

    // Focus that lands in the scrolled form brings its control whole into view, ring included (accessibility.md: a container
    // that scrolls a focus into view brings its ring with it).
    function revealFocus(item: Item) {
        for (let at = item; at; at = at.parent) {
            if (at === scroller.contentItem) {
                Reveal.intoView(item, item.height, Geometry.focusRingReach);
                return;
            }
        }
    }

    Connections {
        target: sheet.open ? sheet.Window.window : null

        function onActiveFocusItemChanged() {
            const now = sheet.Window.window.activeFocusItem;
            if (!now || now === memo.lastFocus)
                return;
            memo.lastFocus = now;
            sheet.revealFocus(now);
        }
    }

    QtObject {
        id: memo

        property Item focused
        property Item beforeAsking
        property string answer
        property var offLayer
        // The control that held the focus last: a window coming back hands it the focus again and, as in a browser, that
        // scrolls nothing.
        property Item lastFocus
    }

    NumberAnimation {
        id: comingIn

        objectName: "comingIn"
        target: sheet
        property: "entry"
        from: 0
        to: 1
        duration: Tokens.durationShort
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeIn
    }

    NumberAnimation {
        id: going

        objectName: "goingUp"
        target: sheet
        property: "entry"
        to: 0
        duration: 0.8 * Tokens.durationShort
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeOut
        onFinished: sheet.gone()
    }

    Rectangle {
        objectName: "shading"
        anchors.fill: parent
        color: Tokens.color.shading
        opacity: sheet.surfaceFades ? 1 : sheet.entry

        // Nothing behind reacts while it is open; a tap on the shading, not on the sheet, is a close request
        // (rekta.js:1932–1936).
        MouseArea {
            id: shadingArea

            anchors.fill: parent
            hoverEnabled: true
            onClicked: mouse => {
                if (!panel.contains(shadingArea.mapToItem(panel, mouse.x, mouse.y)))
                    sheet.request("cancel");
            }
            onWheel: {}
        }
    }

    // `margin: 0 auto auto; width: min(32rem, 100%); max-height: calc(100dvh - space-xl)`; the bottom edge a hairline
    // in text-contrast-low, the bottom corners radius-m (rekta.css:1100–1102).
    Rectangle {
        id: panel

        objectName: "panel"
        x: (sheet.width - width) / 2
        width: Math.min(Geometry.sheetMaxWidth, sheet.width)
        height: Math.min(sheet.height - Tokens.spaceXl, scroller.contentHeight + Geometry.hairline)
        opacity: sheet.surfaceFades ? 1 : sheet.entry
        // Faded as one, as CSS opacity is, so the hairline beneath does not show through the ground.
        layer.enabled: sheet.entry < 1
        color: Tokens.color.textContrastLow
        radius: Tokens.radiusM
        topLeftRadius: 0
        topRightRadius: 0
        Accessible.role: Accessible.Dialog
        Accessible.name: sheet.title
        transform: Translate {
            y: sheet.shift
        }

        // Tab from the last control comes round to the first, Shift+Tab from the first to the last.
        FocusGuard {
            id: startGuard

            onActiveFocusChanged: {
                if (activeFocus)
                    endGuard.nextItemInFocusChain(false).forceActiveFocus(Qt.BacktabFocusReason);
            }
        }

        Rectangle {
            width: parent.width
            height: parent.height - Geometry.hairline
            color: Tokens.color.bg
            radius: parent.radius
            topLeftRadius: 0
            topRightRadius: 0

            Flickable {
                id: scroller

                // `padding: space-l space-m`, space-xl at the sides in a sideways viewport (rekta.css:1101, :1462–1466)
                readonly property real inset: sheet.sideways ? Tokens.spaceXl : Tokens.spaceM

                objectName: "scroller"
                anchors.fill: parent
                contentWidth: width
                contentHeight: 2 * Tokens.spaceL + (sheet.asking ? question.height : form.height)
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                // `.rk-sheet > * + * { margin-top: space-m }` (rekta.css:1110)
                Column {
                    id: form

                    objectName: "form"
                    visible: !sheet.asking
                    x: scroller.inset
                    y: Tokens.spaceL
                    width: scroller.width - 2 * scroller.inset
                    spacing: Tokens.spaceM

                    Heading {
                        kicker: sheet.kicker
                        title: sheet.title
                        besideClose: sheet.closeButton
                    }
                }

                // The question takes the sheet's place, in it (rekta.css:1128).
                Column {
                    id: question

                    objectName: "ask"
                    visible: sheet.asking
                    x: scroller.inset
                    y: Tokens.spaceL
                    width: scroller.width - 2 * scroller.inset
                    spacing: Tokens.spaceM
                    Accessible.role: Accessible.Grouping
                    Accessible.name: sheet.askTitle

                    Heading {
                        kicker: sheet.askKicker
                        title: sheet.askTitle
                    }

                    Actions {
                        width: parent.width

                        Button {
                            id: keep

                            objectName: "keep"
                            variant: "primary"
                            text: sheet.keepWord
                            onClicked: sheet.keepEditing()
                        }

                        Button {
                            objectName: "discard"
                            text: sheet.discardWord
                            onClicked: sheet.leave(memo.answer)
                        }
                    }
                }

                // `.rk-sheet-close { position: absolute; top: space-xs; right: space-xs }` (rekta.css:1125)
                IconButton {
                    objectName: "close"
                    visible: sheet.closeButton && !sheet.asking
                    x: scroller.width - Tokens.spaceXs - width
                    y: Tokens.spaceXs
                    icon: "close"
                    label: "close"
                    variant: "quiet"
                    onClicked: sheet.request("cancel")
                }
            }
        }

        FocusGuard {
            id: endGuard

            onActiveFocusChanged: {
                if (activeFocus)
                    startGuard.nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocusReason);
            }
        }
    }

    // A kicker, then the question as a group heading (forms.md, "A form in a sheet").
    component Heading: Column {
        id: heading

        property alias kicker: kickerText.text
        property alias title: titleText.text
        // The kicker keeps clear of the close button (rekta.css:1126).
        property bool besideClose: false

        width: parent.width
        visible: kicker !== "" || title !== ""
        // `.rk-sheet .rk-kicker + * { margin-top: space-xs }` (rekta.css:1111)
        spacing: Tokens.spaceXs

        Kicker {
            id: kickerText

            width: parent.width
            visible: text !== ""
            rightPadding: heading.besideClose ? Tokens.touchTarget : 0
        }

        GroupHeading {
            id: titleText

            width: parent.width
            visible: text !== ""
        }
    }

    // Takes the focus only to pass it on.
    component FocusGuard: Item {
        activeFocusOnTab: true
        Accessible.ignored: true
    }
}
