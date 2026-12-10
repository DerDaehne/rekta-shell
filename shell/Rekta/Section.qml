import QtQuick

// A panorama section (layout.md:76–123; rekta.css `.rk-sec`, :1195–1203, :1577): a heading and what belongs to it,
// space-xl above and below, the heading space-l above what follows it and the blocks after it space-m apart. Sideways
// it scrolls vertically within itself when its content is taller than the panorama's box; stacked (compact) it takes
// its content's height and stands space-xl below the section above, with no line between (rekta.css:1198–1200).
// Sideways its scroller clips, so it reaches a focus ring's reach past the section's leading edge and keeps the content
// where the section stands (rekta.css:1573–1577); stacked nothing clips.
Item {
    id: section

    property string title
    // The width of the content and its padding; 0: the panorama's section width.
    property real sectionWidth: 0
    // Rekta's is the default; a place may set a larger one.
    property var headingToken: Tokens.fontSizeGroup
    property real placeWidth: Window.width
    // Set by the panorama: stacked top to bottom (compact), and not the first one.
    property bool stacked: false
    property bool separated: false
    readonly property bool headingFocused: headline.activeFocus
    // The scrollbar's gutter (layout.md:48–52): while the section overflows it is this much wider than the panorama gives
    // its body, which stays as wide as without it; stacked or fitting there is none. Written when the heights change and not
    // bound: the panorama lays out in the middle of the scroller's content height changing, and a binding would read it there.
    property real gutter: 0
    // The width the panorama gives the content and its padding, the gutter not counted: the content is laid out before the
    // gutter widens the section, not again once it has.
    property real bodyWidth: width
    // What the scroller keeps free of a ring at its leading edge, and scrolls a focus in with at its ends.
    readonly property real ringReach: stacked ? 0 : Geometry.focusRingReach
    readonly property alias scroller: scroller
    // Where the section's content stands, in the section's own coordinates.
    readonly property alias contentItem: slot
    property alias contentY: scroller.contentY
    property alias contentHeight: scroller.contentHeight
    readonly property alias moving: scroller.moving
    default property alias content: blocks.data

    // The section's heading takes the focus when a jump asks for it (rekta.js focusHeading(), :232–238).
    function focusHeading() {
        headline.forceActiveFocus(Qt.TabFocusReason);
    }

    // A stacked section after the first stands space-xl below the one before it, which gives the space (rekta.css:1200).
    readonly property real topSpace: stacked && separated ? 0 : Tokens.spaceXl

    implicitHeight: topSpace + column.height + Tokens.spaceXl

    // What the gutter is in a box `boxHeight` high, read from the content alone: a place that sizes one section by its neighbours'
    // gutters reads it in the same pass as the neighbour overflows, before the panorama has set the neighbour's height.
    function gutterIn(boxHeight: real, stackedBox: bool): real {
        return stackedBox || implicitHeight - boxHeight <= 1 ? 0 : Geometry.scrollbarGutter;
    }

    function fitGutter() {
        gutter = gutterIn(height, stacked);
    }

    onImplicitHeightChanged: fitGutter()
    onHeightChanged: fitGutter()
    onStackedChanged: fitGutter()

    Flickable {
        id: scroller

        // The scroll padding of a focus brought into view (rekta.css:1577 `scroll-padding-block`).
        readonly property real ringRoom: section.ringReach

        x: -section.ringReach
        width: section.width + section.ringReach
        height: section.height
        contentWidth: width
        contentHeight: section.implicitHeight
        interactive: !section.stacked
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: !section.stacked

        Item {
            id: slot

            x: section.ringReach
            width: section.width
            height: section.implicitHeight

            Column {
                id: column

                y: section.topSpace
                // Sideways a section keeps space-s clear on the right (rekta.css:1577).
                width: section.stacked ? section.width : section.bodyWidth - Tokens.spaceS
                spacing: Tokens.spaceL

                GroupHeading {
                    id: headline

                    objectName: "heading"
                    width: parent.width
                    sizeToken: section.headingToken
                    placeWidth: section.placeWidth
                    text: section.title
                    visible: text !== ""
                    // No tab stop of its own (rekta.js:232–238 gives it tabindex -1); once a jump has put the focus on it, Tab
                    // goes on into the section.
                    activeFocusOnTab: activeFocus
                    Accessible.role: Accessible.Heading
                    Accessible.name: text

                    FocusRing {
                        shown: headline.activeFocus
                    }
                }

                Column {
                    id: blocks

                    objectName: "blocks"
                    width: parent.width
                    spacing: Tokens.spaceM
                }
            }
        }
    }

    ThinScrollbar {
        id: bar

        view: scroller
        visible: !section.stacked
    }
}
