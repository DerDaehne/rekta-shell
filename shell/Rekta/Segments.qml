pragma ComponentBehavior: Bound

import QtQuick

// Two to five options seen at a glance (forms.md, "Inputs"; rekta.css:556–578): joined buttons, the chosen one in ink
// whatever the accent (colour.md:267–274). On a choice made here the ink block slides over from the old one and the
// chosen label turns light halfway (motion.md, segments). Disabled, the frames and words grey and the chosen one is a
// grey block with `bg` words, and the reason stands beside it on the words' line while it fits the width, else below,
// wrapped within the width (the hint is inline after the control, forms.md, "Disabled controls say why"). One option
// alone can be disabled too: it greys the same way, the keys pass over it, and its reason stands beside
// (rekta.css:575–578).
Item {
    id: segments

    property list<string> options
    property int currentIndex: 0
    property string disabledReason
    readonly property bool disabled: disabledReason !== ""
    // The options that cannot be chosen now, by index, and why.
    property list<int> disabledOptions
    property string disabledOptionsReason
    // The reason beside the options: the whole control's first.
    readonly property string reason: disabled ? disabledReason : disabledOptions.length > 0 ? disabledOptionsReason : ""
    // True while a choice made here slides; the first drawing and a choice set from outside stand still.
    property bool sliding: false

    signal activated(int index)

    function choosable(index: int): bool {
        return !disabled && index >= 0 && index < options.length && !disabledOptions.includes(index);
    }

    // The nearest option that can be chosen from `from` on in steps of `by`, or the current one at the end.
    function nextChoosable(from: int, by: int): int {
        for (let index = from + by; index >= 0 && index < options.length; index += by) {
            if (choosable(index))
                return index;
        }
        return currentIndex;
    }

    function optionAt(x: real): int {
        for (let index = 0; index < repeater.count; index++) {
            const option = repeater.itemAt(index);
            if (x >= option.x && x < option.x + option.width)
                return index;
        }
        return -1;
    }

    function choose(index: int) {
        if (!choosable(index) || index === currentIndex)
            return;
        sliding = true;
        slideEnd.restart();
        currentIndex = index;
        activated(index);
    }

    // The options alone, without the reason beside or below them.
    readonly property real optionsWidth: group.width
    // Beside the options as wide as the reason runs; the width it is given decides where the reason stands.
    readonly property bool whyBeside: group.width + Tokens.spaceS + why.implicitWidth <= width

    implicitWidth: group.width + (reason !== "" ? Tokens.spaceS + why.implicitWidth : 0)
    implicitHeight: reason !== "" && !whyBeside ? why.y + why.height : group.height
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: options[currentIndex] ?? ""
    Accessible.description: reason
    Accessible.checkable: true
    Accessible.checked: true

    onOptionsChanged: {
        if (options.length > 5)
            console.warn(`Segments: ${options.length} options; more than five belong in a select (forms.md)`);
    }

    Keys.onPressed: event => {
        const moves = {
            [Qt.Key_Left]: nextChoosable(currentIndex, -1),
            [Qt.Key_Up]: nextChoosable(currentIndex, -1),
            [Qt.Key_Right]: nextChoosable(currentIndex, 1),
            [Qt.Key_Down]: nextChoosable(currentIndex, 1),
            [Qt.Key_Home]: nextChoosable(-1, 1),
            [Qt.Key_End]: nextChoosable(options.length, -1)
        };
        if (!(event.key in moves))
            return;
        choose(moves[event.key]);
        event.accepted = true;
    }

    Timer {
        id: slideEnd

        interval: Tokens.durationShort
        onTriggered: segments.sliding = false
    }

    Item {
        id: group

        // The words' baseline, so the reason beside it sits on the same line.
        baselineOffset: repeater.count > 0 ? (repeater.itemAt(0) as Item).baselineOffset : 0
        implicitWidth: row.implicitWidth
        implicitHeight: Tokens.controlHeight

        Rectangle {
            id: slide

            readonly property Rectangle chosen: repeater.count > 0 ? repeater.itemAt(segments.currentIndex) as Rectangle : null

            objectName: "slide"
            visible: chosen !== null
            x: chosen ? chosen.x : 0
            width: chosen ? chosen.width : 0
            height: parent.height
            topLeftRadius: chosen ? chosen.topLeftRadius : 0
            bottomLeftRadius: chosen ? chosen.bottomLeftRadius : 0
            topRightRadius: chosen ? chosen.topRightRadius : 0
            bottomRightRadius: chosen ? chosen.bottomRightRadius : 0
            color: segments.disabled || segments.disabledOptions.includes(segments.currentIndex) ? Tokens.color.disabled : Tokens.color.textPrimary

            Behavior on x {
                enabled: segments.sliding

                NumberAnimation {
                    duration: Tokens.durationShort
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeBase
                }
            }
            Behavior on width {
                enabled: segments.sliding

                NumberAnimation {
                    duration: Tokens.durationShort
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeBase
                }
            }
        }

        Row {
            id: row

            objectName: "options"
            spacing: -Geometry.segmentBorder

            Repeater {
                id: repeater

                model: segments.options

                delegate: Rectangle {
                    id: option

                    baselineOffset: word.y + word.baselineOffset
                    required property string modelData
                    required property int index
                    readonly property bool chosen: index === segments.currentIndex
                    readonly property bool first: index === 0
                    readonly property bool last: index === segments.options.length - 1
                    readonly property bool greyed: segments.disabled || segments.disabledOptions.includes(index)
                    // The chosen label waits for the sliding block and turns light halfway; the one left turns dark at once.
                    property bool lit: false

                    onChosenChanged: {
                        if (chosen && segments.sliding && Tokens.durationShort > 0)
                            lightUp.restart();
                        else
                            lit = chosen;
                    }
                    Component.onCompleted: lit = chosen

                    implicitWidth: word.implicitWidth + 2 * (Tokens.controlPadding + Geometry.segmentBorder)
                    height: Tokens.controlHeight
                    color: "transparent"
                    border.width: Geometry.segmentBorder
                    border.color: greyed ? Tokens.color.disabled : Tokens.color.textPrimary
                    topLeftRadius: first ? Tokens.radiusS : 0
                    bottomLeftRadius: first ? Tokens.radiusS : 0
                    topRightRadius: last ? Tokens.radiusS : 0
                    bottomRightRadius: last ? Tokens.radiusS : 0
                    z: chosen ? 1 : 0
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData
                    Accessible.checked: chosen
                    // Disabled to assistive technology; the whole control stays one focus stop and says why.
                    enabled: !segments.disabledOptions.includes(index)

                    Text {
                        id: word

                        anchors.centerIn: parent
                        text: option.modelData
                        font.family: Tokens.fontSans
                        font.pixelSize: Tokens.fontSizeS
                        font.weight: Tokens.fontWeightSemibold
                        color: option.greyed ? (option.chosen ? Tokens.color.bg : Tokens.color.disabled) : option.lit ? Tokens.color.bg : Tokens.color.textPrimary
                    }

                    Timer {
                        id: lightUp

                        interval: Tokens.durationShort / 2
                        onTriggered: option.lit = option.chosen
                    }

                    // A pointer gives no focus, so the ring shows only for the keyboard, like :focus-visible.
                    TapHandler {
                        onTapped: segments.choose(option.index)
                    }
                }
            }
        }

        FocusRing {
            shown: segments.activeFocus
        }

        HoverHandler {
            id: hover

            cursorShape: segments.disabled || segments.disabledOptions.includes(segments.optionAt(hover.point.position.x)) ? Qt.ForbiddenCursor : Qt.PointingHandCursor
        }
    }

    Hint {
        id: why

        objectName: "why"
        x: segments.whyBeside ? group.width + Tokens.spaceS : 0
        y: segments.whyBeside ? group.baselineOffset - baselineOffset : group.height + Tokens.spaceXs
        width: segments.whyBeside ? implicitWidth : segments.width
        visible: segments.reason !== ""
        text: segments.reason
    }
}
