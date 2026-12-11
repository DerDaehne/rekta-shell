pragma ComponentBehavior: Bound

import QtQuick

// A control of the app bar (navigation.md, "App bar"; rekta.css:841–854, :1416): a glyph and a word, never a glyph
// alone, at least 48px square in every density, no frame; hover and press lay `hover` under it, and so does a surface
// of its own while it is open (navigation.md:483–495; rekta.css:849). A click gives no focus, so the ring shows only
// for the keyboard. A control that cannot act stays focusable and is read with its reason; the reason shows as its
// tooltip (on touch when it is tapped) and moves into "more" with it, as Rekta has it in the bar (forms.md:392–402). A
// count follows the word ("meldungen 3"); a new count peeks in as a live tile's news does (motion.md, "Live tile news";
// rekta.js tileUpdate()): the old one leaves upwards over 0.6 × duration-moderate while the new one rises from below
// over 0.8 ×, after 0.2 ×; with news on other tiles at once, one after another (Greet).
Item {
    id: control

    property string icon
    property string text
    // 0 shows none.
    property int count: 0
    // How long the count's peek waits for its step among the tiles with news at once, in ms.
    property real peekWait: 0
    // What it is called where it is read: by assistive technology and in "more".
    property string words: count > 0 ? `${text} ${count}` : text
    property string disabledReason
    // Shown when the pointer rests on it or focus reaches it, as a disabled control shows its reason.
    property string tip
    readonly property string tipText: disabled ? disabledReason : tip
    // An image URL shown as a picture icon instead of the glyph, such as a program's icon.
    property string picture
    // A running thing (navigation.md, "Running things in the bar"; rekta.css:859–861): no wider than two tile units, its
    // word cut with an ellipsis, in text-contrast-high unless it is the one in front (`inFront`).
    property bool running: false
    property bool inFront: false
    // Higher stays longer when the bar is full; the least important moves into "more" first (rekta.js appbar()).
    property int priority: 0
    // Shown instead of the glyph and the word, from the padding on, such as a clock's two lines; `text` still names it.
    property Item face: null
    // Moved into "more"; the bar sets it.
    property bool overflowed: false
    // False while there is nothing for the control to do: it is gone from the bar, not counted in its layout.
    property bool present: true
    // Set by the bar; false before it has laid itself out and while it lays itself out in a new room: the control then
    // comes and goes at once.
    property bool animated: false
    // It is there for the bar: present and not in "more".
    readonly property bool wanted: present && !overflowed
    // Kept out of sight by the bar until it has a place there.
    property bool held: false
    // Gives way to what rises from it, such as a toast it counts: the face (glyph, word and count) leaves upwards as the
    // old count of a peek does and comes back with the second half of a flip, as a live tile's news (motion.md:185;
    // rekta.js:4529, :4515). The width stays and the control takes no press while away; a count that changes meanwhile
    // comes back with the face, without a peek of its own.
    property bool away: false
    // The floating surface the control opens, if any. A press that finds it open only closes it.
    property FloatSurface opens: null
    // The surfaces of the controls moved into this one ("more"); they open at it, so a press on it closes them too.
    property var opensForMoved: []
    readonly property var surfaces: [opens].concat(opensForMoved).filter(surface => surface)
    // It opens a surface of its own, and says so to assistive technology.
    property bool expandable: opens !== null
    // That surface is open: the control holds the press tint until it closes, and says it is expanded.
    property bool expanded: expandable && opens !== null && opens.open
    property bool pressFoundOpen: false
    readonly property bool showing: wanted && !held
    // While it fades out it stays where it was, and the bar closes the gap after it (motion.md, "Arriving, leaving").
    readonly property bool fading: fadeRun.running && !fade.arriving
    readonly property bool disabled: disabledReason !== ""
    readonly property bool hovered: hover.hovered
    readonly property bool pressed: tap.pressed
    readonly property color ink: disabled ? Tokens.color.disabled : running && !inFront ? Tokens.color.textContrastHigh : Tokens.color.textPrimary
    readonly property real maxWidth: running ? 2 * Tokens.tileUnit : Infinity

    signal clicked

    // It is no longer there and has yet to fade out: true before its fade begins too, which `fading` is not.
    function leavingUnfaded(): bool {
        return !present && visible && animated && opacity > 0 && Tokens.durationShort > 0;
    }

    // Every way of pressing the control ends here; it acts only when it may.
    function click() {
        if (!disabled)
            clicked();
    }

    implicitWidth: box.implicitWidth
    implicitHeight: box.height
    visible: showing || fading
    opacity: fade.opacity
    enabled: !away
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: words
    Accessible.description: disabledReason
    Accessible.selected: inFront
    Accessible.onPressAction: click()

    ExpandedState {
        target: control
        expandable: control.expandable
        expanded: control.expanded
    }

    onShowingChanged: {
        fade.arriving = showing;
        if (animated && Tokens.durationShort > 0) {
            fadeRun.restart();
            return;
        }
        fadeRun.stop();
        fade.phase = 1;
    }
    onAwayChanged: {
        giveWay.back = !away;
        if (giveWayRun.duration > 0) {
            giveWayRun.restart();
            return;
        }
        giveWayRun.stop();
        giveWay.phase = 1;
    }
    // The bar lays out at once, so a fade still running ends.
    onAnimatedChanged: {
        if (!animated)
            fadeRun.complete();
    }

    // The last fade, in or out (rekta.js enter(), :4394–4404, and leave(), :4405–4418): phase runs 0 to 1, linear, over
    // the fade's time, and each way eases its own curve from its far end, as Rekta's keyframes do.
    QtObject {
        id: fade

        objectName: "fade"
        property bool arriving: true
        property real phase: 1
        readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
        readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
        readonly property real opacity: arriving ? easeIn.valueForProgress(phase) : 1 - easeOut.valueForProgress(phase)
    }

    NumberAnimation {
        id: fadeRun

        objectName: "fadeRun"
        target: fade
        property: "phase"
        from: 0
        to: 1
        duration: fade.arriving ? Tokens.durationShort : Geometry.leaveShare * Tokens.durationShort
    }

    // The first count is no news.
    Component.onCompleted: {
        peek.now = count;
        peek.ready = true;
    }
    onCountChanged: {
        if (!peek.ready)
            return;
        peek.was = peek.now;
        peek.now = count;
        if (away) {
            peekRun.complete();
            return;
        }
        peekWait = 0;
        peekRun.restart();
        Greet.join(control);
    }

    // Its step comes (Greet): the peek starts over behind the wait, nothing having moved yet.
    function waitFor(ms: real) {
        peekWait = ms;
        if (ms === 0 || !peekRun.running)
            return;
        peek.phase = 0;
        peekRun.restart();
    }

    // Focus comes only from the keyboard, so the tip shows at once.
    onActiveFocusChanged: {
        if (tipText === "")
            return;
        if (activeFocus)
            Tips.show(box, tipText);
        else
            Tips.leave(box);
    }

    onFaceChanged: {
        if (face)
            face.parent = features;
    }

    Keys.onPressed: event => {
        if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key))
            return;
        event.accepted = true;
        // A held key acts once.
        if (!event.isAutoRepeat)
            click();
    }

    Item {
        id: box

        readonly property real glyph: (control.icon !== "" || control.picture !== "") && !control.face ? Geometry.appBarGlyph + Geometry.appBarControlGap : 0
        readonly property real content: control.face ? control.face.implicitWidth : glyph + label.implicitWidth + figure.implicitWidth

        objectName: "box"
        // Whole pixels, so the bar sets its controls on whole pixels.
        implicitWidth: Math.ceil(Math.min(control.maxWidth, Math.max(Geometry.appBarControl, content + 2 * Geometry.appBarControlPadding)))
        // As wide as the control: the bar glides it from the old width to the new while the content stands as it will be.
        width: control.width
        height: Geometry.appBarControl

        Rectangle {
            objectName: "press"
            anchors.fill: parent
            color: Tokens.color.hover
            opacity: (control.hovered || control.pressed || control.expanded) && !control.disabled ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Tokens.durationShort
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeBase
                }
            }
        }

        // What gives way: the glyph, the word and the count, or the control's own face.
        Item {
            id: features

            // The height of the face's line; a peek travels a share of it.
            readonly property real lineHeight: control.face ? control.face.height : Math.max(box.glyph > 0 ? Geometry.appBarGlyph : 0, label.height)

            objectName: "face"
            anchors.fill: parent
            opacity: 1 - giveWay.gone
            transform: [
                Translate {
                    y: -Tokens.peekTravel * features.lineHeight * giveWay.gone
                },
                // About the middle of the face, as a flip turns what it turns about its middle.
                Rotation {
                    axis {
                        x: 1
                        y: 0
                        z: 0
                    }
                    origin.x: Geometry.appBarControlPadding + box.content / 2
                    origin.y: features.height / 2
                    distanceToPlane: Tokens.turnstilePerspective
                    angle: giveWay.angle
                }
            ]

            Icon {
                objectName: "glyph"
                x: Geometry.appBarControlPadding
                anchors.verticalCenter: parent.verticalCenter
                visible: box.glyph > 0 && control.picture === ""
                name: control.icon
                size: Geometry.appBarGlyph
                color: control.ink
            }

            PictureIcon {
                objectName: "picture"
                x: Geometry.appBarControlPadding
                anchors.verticalCenter: parent.verticalCenter
                width: Geometry.appBarGlyph
                height: Geometry.appBarGlyph
                visible: control.picture !== "" && !control.face
                source: control.picture
            }

            Text {
                id: label

                objectName: "label"
                visible: !control.face
                x: Geometry.appBarControlPadding + box.glyph
                anchors.verticalCenter: parent.verticalCenter
                text: control.text
                // Cut where the control reaches its widest (rekta.css:860).
                width: Math.min(implicitWidth, control.maxWidth - x - Geometry.appBarControlPadding)
                elide: Text.ElideRight
                font.family: Tokens.fontSans
                font.features: Typeface.features
                font.pixelSize: Tokens.fontSizeXs
                font.weight: Tokens.fontWeightSemibold
                color: control.ink
            }

            // The space before the count belongs to it, so at 0 the word stands alone.
            CountText {
                id: figure

                objectName: "count"
                value: peek.now
                opacity: peek.rising
                transform: Translate {
                    y: Tokens.peekTravel * figure.height * (1 - peek.rising)
                }
            }

            CountText {
                id: ghost

                objectName: "ghost"
                value: peek.was
                visible: peekRun.running
                opacity: 1 - peek.leaving
                Accessible.ignored: true
                transform: Translate {
                    y: -Tokens.peekTravel * ghost.height * peek.leaving
                }
            }
        }

        FocusRing {
            shown: control.activeFocus
        }

        TapHandler {
            id: tap

            // A slow click is still a click.
            longPressThreshold: 0

            onTapped: eventPoint => {
                if (control.pressFoundOpen) {
                    control.surfaces.forEach(surface => surface.closeAs("second-press"));
                    return;
                }
                control.click();
                if (control.disabled && eventPoint.device.type === PointerDevice.TouchScreen)
                    Tips.showTapped(box, control.disabledReason);
            }
            onPressedChanged: {
                if (!pressed)
                    return;
                control.pressFoundOpen = control.surfaces.some(surface => surface.open);
                Tips.hide();
            }
        }

        HoverHandler {
            id: hover

            cursorShape: control.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor

            // A finger brings the reason with a tap instead, which stays (Tips.showTapped).
            onHoveredChanged: {
                if (control.tipText === "")
                    return;
                if (hovered)
                    Tips.rest(box, control.tipText);
                else
                    Tips.leave(box);
            }
        }
    }

    component CountText: Text {
        property int value

        visible: !control.face && value > 0
        x: label.x + label.implicitWidth
        anchors.verticalCenter: parent.verticalCenter
        text: value > 0 ? ` ${value}` : ""
        font.family: Tokens.fontSans
        font.pixelSize: Tokens.fontSizeXs
        font.weight: Tokens.fontWeightSemibold
        font.features: Typeface.tabular
        color: control.ink
    }

    // The count as it was and as it is; phase runs 0 to 1, linear, and each count eases its own share of it.
    QtObject {
        id: peek

        objectName: "peek"
        property bool ready: false
        property int was: 0
        property int now: 0
        property real phase: 1
        readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
        readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
        readonly property real leaving: easeOut.valueForProgress(Math.min(1, phase / Geometry.peekOutShare))
        readonly property real rising: easeIn.valueForProgress(Math.max(0, (phase - Geometry.peekInDelay) / Geometry.peekInShare))
    }

    // The wait before the peek, then the peek itself; its duration is the peek's own.
    SequentialAnimation {
        id: peekRun

        readonly property alias duration: peekMotion.duration

        objectName: "peekRun"

        PauseAnimation {
            duration: control.peekWait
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

    // The face's last way, away or back; phase runs 0 to 1, linear, over that way's time, and each way eases its own curve.
    QtObject {
        id: giveWay

        objectName: "giveWay"
        property bool back: true
        property real phase: 1
        readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
        readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
        // How far the face has gone up and faded on its way away, and its angle on the way back.
        readonly property real gone: back ? 0 : easeOut.valueForProgress(phase)
        readonly property real angle: back ? Tokens.flipAngle * (1 - easeIn.valueForProgress(phase)) : 0
    }

    NumberAnimation {
        id: giveWayRun

        objectName: "giveWayRun"
        target: giveWay
        property: "phase"
        from: 0
        to: 1
        duration: giveWay.back ? Tokens.durationModerate / 2 : Geometry.peekOutShare * Tokens.durationModerate
    }
}
