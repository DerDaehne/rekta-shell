import QtQuick

// The large busy line (data.md, "The large busy line"; `.rk-busy-large`, rekta.css:800–815) for a long wait that
// holds the whole screen: a segment runs along a thick line across the middle, with the word above it. The segment
// always runs from the left to the right, in every language (rekta.css:802–803); under reduced motion the line stands
// whole in text-contrast-medium and the word keeps its ink.
Item {
    id: line

    // What is happening; said above the line and to assistive technology.
    property string text
    property color ink: Tokens.color.textPrimary

    implicitHeight: Tokens.spaceS
    Accessible.role: Accessible.ProgressBar
    Accessible.name: text

    BusySegment {
        objectName: "busySegment"
        x: (1 - Tokens.busyLargeTrack) / 2 * line.width
        width: Tokens.busyLargeTrack * line.width
        height: parent.height
        ink: Tokens.reducedMotion ? Tokens.color.textContrastMedium : line.ink
    }

    // Takes no room: it stands above the line, so the line keeps its own height.
    // ponytail: Qt has no `text-wrap: balance`; a word of few syllables rarely wraps, a two-line word may have unequal
    // lines. Upgrade: balance the lines when a place needs it.
    NavTitle {
        objectName: "word"
        width: line.width
        y: -Tokens.spaceL - height
        visible: line.text !== ""
        text: line.text
        color: line.ink
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
}
