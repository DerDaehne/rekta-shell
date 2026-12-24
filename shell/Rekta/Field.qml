import QtQuick

// A text field (forms.md, "Fields"): the label above, the input, and below it a hint that turns into the error when
// there is one. Required fields carry no mark; an optional one says so in its label. A field that cannot be edited
// stays focusable and says why.
Column {
    id: field

    property string label
    property bool optional: false
    property string optionalWord: "(optional)"
    property string hint
    property string error
    property string placeholder
    property string disabledReason
    property alias text: input.text
    // TextInput.Password hides what is typed, as `type="password"` does.
    property alias echoMode: input.echoMode
    // Takes no typing for a while (`readonly`), looking as it does; what it holds stays.
    property bool readOnly: false
    readonly property bool hasError: error !== ""
    readonly property bool disabled: disabledReason !== ""
    // Where the input's frame starts, for a control beside the field to line up with it.
    readonly property alias inputY: box.y

    signal accepted

    // Focus in the input with all it holds selected, so typing replaces it and nothing is thrown away (forms.md, "When
    // the server says no").
    function selectAll() {
        input.forceActiveFocus();
        input.selectAll();
    }

    // Answers a send that was refused: the input goes nudge-distance towards its trailing edge and comes back, once
    // (motion.md, "Refusal"; rekta.js refuse()). It takes typing all along; a refusal on the way begins where it stands.
    function refuse() {
        if (!Tokens.reducedMotion)
            wave.restart();
    }

    Component.onCompleted: line.standing = true
    onHasErrorChanged: {
        if (hasError && line.standing)
            line.arrive();
    }

    SequentialAnimation {
        id: wave

        objectName: "wave"

        NumberAnimation {
            target: nudge
            property: "x"
            to: Tokens.nudgeDistance
            duration: Tokens.durationPress
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }

        NumberAnimation {
            target: nudge
            property: "x"
            to: 0
            duration: Tokens.durationShort
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeLanding
        }
    }

    spacing: Tokens.spaceXs

    // The label in xs semibold (rekta.css:489); "(optional)" after it in regular (:511).
    Row {
        FieldLabel {
            objectName: "label"
            text: field.label
        }

        Text {
            objectName: "optional"
            visible: field.optional
            // The space belongs to the label's text, as in `<label>name <span class="rk-optional">`.
            text: ` ${field.optionalWord}`
            font.family: Tokens.fontSans
            font.features: Typeface.features
            font.pixelSize: Tokens.fontSizeXs
            font.weight: Tokens.fontWeightRegular
            color: Tokens.color.textContrastHigh
        }
    }

    Rectangle {
        id: box

        objectName: "box"
        width: field.width
        implicitHeight: Tokens.controlHeight
        color: Tokens.color.bg
        transform: Translate {
            id: nudge
        }
        border.width: field.hasError ? Geometry.inputErrorBorder : Geometry.inputBorder
        border.color: {
            if (field.hasError)
                return Tokens.color.statusErrorFull;
            if (field.disabled)
                return Tokens.color.disabled;
            return input.activeFocus ? Tokens.color.textPrimary : Tokens.color.textContrastMedium;
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Tokens.durationShort
                easing.type: Easing.Bezier
                easing.bezierCurve: Tokens.easeBase
            }
        }

        TextInput {
            id: input

            objectName: "input"
            anchors.fill: parent
            // The thicker error border takes its extra pixel from the padding, so the text stays where it was.
            leftPadding: Geometry.inputPadding - (box.border.width - Geometry.inputBorder)
            rightPadding: leftPadding
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            readOnly: field.disabled || field.readOnly
            activeFocusOnTab: true
            font.family: Tokens.fontSans
            font.features: Typeface.features
            font.pixelSize: Tokens.fontSizeS
            color: field.disabled ? Tokens.color.disabled : Tokens.color.textPrimary
            selectionColor: Tokens.color.accent
            selectedTextColor: Tokens.color.textOnAccent
            Accessible.name: field.label
            Accessible.description: hintLine.text

            onAccepted: field.accepted()

            Text {
                objectName: "placeholder"
                anchors.fill: parent
                leftPadding: input.leftPadding
                verticalAlignment: Text.AlignVCenter
                visible: input.text === ""
                text: field.placeholder
                font: input.font
                color: Tokens.color.textContrastMedium
            }
        }

        FocusRing {
            objectName: "ring"
            shown: input.activeFocus
            caret: !input.readOnly
        }
    }

    // The error comes like every message in place, once; new words in it do not move it again (motion.md, "A message in
    // place"; rekta.js messageIn()).
    Row {
        id: line

        property real arrival: 1
        // What it says from the first does not arrive.
        property bool standing: false

        function arrive() {
            if (Tokens.durationModerate > 0)
                arriving.restart();
        }

        objectName: "line"
        width: field.width
        visible: hintLine.text !== ""
        spacing: Geometry.tagGap
        opacity: arrival
        transform: Translate {
            y: -(1 - line.arrival) * Geometry.arriveDrop
        }

        NumberAnimation {
            id: arriving

            objectName: "arriving"
            target: line
            property: "arrival"
            from: 0
            to: 1
            duration: Tokens.durationModerate
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeLanding
        }

        // An error starts with the error square, the tag's 8px mark 6px before the words (rekta.css:509).
        Rectangle {
            objectName: "errorMark"
            // An inline-block sits on the baseline of the first line.
            y: hintLine.baselineOffset - height
            visible: field.hasError
            width: Geometry.tagMark
            height: Geometry.tagMark
            color: Tokens.color.statusErrorFull
        }

        Hint {
            id: hintLine

            objectName: "hint"
            width: parent.width - (field.hasError ? Geometry.tagMark + parent.spacing : 0)
            text: field.hasError ? field.error : field.disabled ? field.disabledReason : field.hint
            color: field.hasError ? Tokens.color.textPrimary : Tokens.color.textContrastHigh
        }
    }
}
