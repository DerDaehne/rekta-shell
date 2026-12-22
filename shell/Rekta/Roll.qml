pragma ComponentBehavior: Bound

import QtQuick

// A digit that changes rolls (motion.md, "News"; rekta.js roll(), :4729–4748; rekta.css:627–631): of the text it is a
// child of, only the characters that changed, counted from the end, move, the old one out upwards and the new one in from
// below, each cut at its own box, over duration-moderate and as a tile's news peeks (TileNews); the others stand. Under reduced motion that time is 0. The text
// is the new one at once, for the layout and for whoever reads it aloud. Only while `running` do the characters stand
// here one by one, and the text hides its own (`color: roll.running ? "transparent" : …`). Give it tabular figures.
Item {
    id: roll

    // The text rolls only where it is seen: `seen` says what the item and its window do not, such as a parent faded out.
    property bool seen: true
    property color ink
    readonly property TextRole words: parent as TextRole
    readonly property alias running: run.running
    property string was
    // The text in pieces while it rolls: [{ x, now, old }], `old` the character that leaves, or null for a piece that stands.
    property var pieces: []

    // A character with none before it at its place, as an hour's new first digit, comes in alone.
    function piecesOf(before: string, after: string): var {
        const late = before.length - after.length;
        const pieces = [];
        for (let k = 0; k < after.length; k++) {
            const old = before.charAt(k + late);
            const stands = old === after[k];
            const last = pieces[pieces.length - 1];
            if (stands && last && last.old === null)
                last.now += after[k];
            else
                pieces.push({
                    x: metrics.advanceWidth(after.slice(0, k)),
                    now: after[k],
                    old: stands ? null : old
                });
        }
        return pieces;
    }

    function change() {
        const before = was;
        was = words.text;
        run.stop();
        if (before === "" || !visible || !seen || Window.visibility === Window.Hidden)
            return;
        pieces = piecesOf(before, was);
        run.start();
    }

    Component.onCompleted: was = words.text

    Connections {
        target: roll.words

        function onTextChanged() {
            roll.change();
        }
    }

    FontMetrics {
        id: metrics

        font: roll.words.font
    }

    QtObject {
        id: peek

        objectName: "peek"
        readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })
        readonly property easingCurve easeIn: ({ type: Easing.Bezier, bezierCurve: Tokens.easeIn })
        // 0 to 1 over duration-moderate, linear; each part eases its own share of it.
        property real phase: 1
        readonly property real leaving: easeOut.valueForProgress(Math.min(1, phase / Geometry.peekOutShare))
        readonly property real rising: easeIn.valueForProgress(Math.max(0, (phase - Geometry.peekInDelay) / Geometry.peekInShare))
    }

    NumberAnimation {
        id: run

        objectName: "run"
        target: peek
        property: "phase"
        from: 0
        to: 1
        duration: Tokens.durationModerate
    }

    component Glyphs: TextRole {
        font: roll.words.font
        lineHeightFactor: roll.words.lineHeightFactor
        wrapMode: Text.NoWrap
        color: roll.ink
        Accessible.ignored: true
    }

    Repeater {
        model: roll.running ? roll.pieces : []

        delegate: Item {
            id: piece

            required property var modelData
            readonly property bool rolls: modelData.old !== null

            objectName: rolls ? "rolling" : "standing"
            x: modelData.x
            width: metrics.advanceWidth(modelData.now)
            height: roll.words.height
            clip: rolls

            Glyphs {
                objectName: "now"
                text: piece.modelData.now
                y: piece.rolls ? Tokens.peekTravel * piece.height * (1 - peek.rising) : 0
                opacity: piece.rolls ? peek.rising : 1
            }

            Glyphs {
                objectName: "old"
                visible: piece.rolls
                text: piece.modelData.old ?? ""
                y: -Tokens.peekTravel * piece.height * peek.leaving
                opacity: 1 - peek.leaving
            }
        }
    }
}
