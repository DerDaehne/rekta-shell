pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// The side panel, the shell's own surface: two tile units wide with a sheet's padding (rekta.css:1207), the full height
// of its host at the trailing edge, on the ground, with no line along its leading edge. It slides all the way in from
// the trailing edge over duration-long and leaves the way it came over duration-short (motion.md:294). As it arrives a
// picture of it slides in while the panel itself takes a press where it will stand (motion.md:51); called up from away,
// its parts rise in that picture (PanelArrival).
// Unlike Rekta's side panel (`.rk-sheet--side`, rekta.css:1235–1246) nothing beside it is
// shaded or blocked. Its pivot picks a facet. Escape, its close button at the top trailing corner
// (states.md:447–453), a touch swipe towards the trailing edge and close() send it away; a tip that shows takes Escape
// first. A swipe from its host (drawIn(), drawOut()) moves it as a finger on it does. Focus starts at the first control
// of the facet in sight, Tab and ↑ ↓ move through the controls, and once the panel has gone the focus goes back. A sheet
// a facet opens lies over the panel's ground (`sheets`); while one is open the panel keeps still. A press anywhere in
// it hides a tip, as scrolling does.
// An area's level, which its opener tile in a facet opens, grows out of the tile over the panel below its head
// (`levels`), on a ground of its own: the facet under it keeps its place and its scroll and takes no focus, press, hover
// or wheel. The back row, Escape and ← from inside it shrink it back into the tile; a change of facet and the panel
// having gone close it at once (states.md:361–394).
FocusScope {
    id: sidePanel

    property list<string> titles
    readonly property alias currentIndex: pivot.currentIndex
    // From show() until it has gone; a host shows its surface while this holds.
    property bool open: false
    // Opened by a pointer: no focus ring shows until a key is pressed (`:focus-visible`).
    property bool ringsHidden: false
    // A text cut short in it shows whole in its tip (states.md:275–276), which its own tooltip draws.
    readonly property bool overflowTips: true
    // Where the lists of its selects float (FloatAnchor).
    readonly property Item floatLayer: floats
    // Runs from 0 to 1 as it comes in, and back to 0 as it leaves.
    property alias entry: passage.entry
    // A swipe draws it in from away, or out from open, until it lets go.
    property bool drawingIn: false
    property bool drawingOut: false
    // A swipe drawing it in that a show or a close took over moves it no more until it lets go.
    property bool swipeInSpent: false
    readonly property real contentWidth: 2.5 * Tokens.tileUnit + Tokens.spaceS
    readonly property real panelWidth: 2 * Tokens.spaceM + contentWidth
    readonly property real shift: (1 - entry) * panelWidth
    default property alias facets: facetHolder.content
    // Where a facet's sheets stand: over the whole ground, pivot included.
    readonly property Item sheets: sheetHolder
    // Where the levels of a facet's areas stand: the panel below its head, the room the facet's scroll fills.
    readonly property Item levels: levelHolder
    readonly property AreaLevel openLevel: Array.from(levelHolder.children).find(child => (child as AreaLevel)?.open) ?? null
    // The level the panel comes in with, also once left, until the levels close.
    property AreaLevel arrivingLevel: null
    readonly property bool sheetOpen: Array.from(sheetHolder.children).some(child => child.open === true)

    // It has gone.
    signal closed

    // Opens on a facet, or turns to it while open; while it leaves, or a swipe draws it in, it comes in.
    function show(index: int, byPointer: bool) {
        if (!open) {
            appear(index);
            // What changed while it was away takes its place first, so that the bands lie where the parts do.
            LayOut.now(facets[index]);
            arrival.rise();
        } else {
            pivot.select(index);
            ringsHidden = byPointer;
            if (!passage.leaving && !drawingIn)
                return;
        }
        endSwipeIn();
        passage.arrive();
        ringsHidden = byPointer;
        // Opening put the focus there, so no tip comes up over the panel's title.
        Tips.holdBack(focusFirst());
    }

    // Opens the level of an area, which grows out of its tile in the open panel (states.md:361–366) and stands as the
    // panel comes in with it, as a first display does (motion.md:139); without one the facet goes to the top. A level that
    // stood gives way first, as the facet under it takes no focus; the focus it held goes to the facet's first control,
    // since Qt leaves the focus on a hidden item.
    function reveal(item: Item) {
        const level = item as AreaLevel;
        // Asked for again, an open level stays as it shows.
        if (level?.open) {
            level.focusFirst();
            return;
        }
        const fromLevel = within(levelHolder, Window.activeFocusItem);
        closeLevels();
        if (level && passage.arriving) {
            level.stand();
            arrivingLevel = level;
            arrival.place();
            return;
        }
        if (level) {
            level.show();
            return;
        }
        scroller.contentY = 0;
        if (fromLevel)
            focusFirst();
    }

    // Shows on a facet from wholly beyond the trailing edge, keeping where the focus was to give it back.
    function appear(index: int) {
        standOn(index);
        memo.focused = Window.activeFocusItem;
        memo.lastFocus = null;
        open = true;
        entry = 0;
    }

    function close() {
        if (!open || passage.leaving)
            return;
        endSwipeIn();
        drawingOut = false;
        passage.leave();
    }

    // A swipe draws it in on "steuerung", `share` of its width, while it is away or this swipe draws it; a swipe that
    // has not come in yet opens nothing. It follows the swipe also under reduced motion, as it is moved by hand.
    function drawIn(share: real) {
        if (swipeInSpent || (!drawingIn && (open || share <= 0)))
            return;
        if (!open) {
            appear(0);
            ringsHidden = true;
            drawingIn = true;
        }
        entry = Math.min(Math.max(0, share), 1);
    }

    // Let go at half its width or more (the half as at pull()), it comes in all the way with the focus on its first
    // control; before, it goes and gives the focus back.
    function letGoIn() {
        swipeInSpent = false;
        if (!drawingIn)
            return;
        drawingIn = false;
        if (entry < 0.5) {
            close();
            return;
        }
        passage.arrive();
        focusFirst();
    }

    function endSwipeIn() {
        swipeInSpent = drawingIn || swipeInSpent;
        drawingIn = false;
    }

    // A swipe draws the open panel out, `share` of its width, as a finger on it does; not over an open sheet.
    function drawOut(share: real) {
        if (!drawingOut && (!open || drawingIn || passage.leaving || sheetOpen))
            return;
        drawingOut = true;
        pull(share * panelWidth);
    }

    function letGoOut() {
        if (!drawingOut)
            return;
        drawingOut = false;
        letGo();
    }

    // A finger pulls it towards the trailing edge; let go past half its width it goes on out, else it comes back.
    // ponytail: half the way alone decides; Rekta lets a flick decide before half (motion.md:83–110). Take its rule.
    function pull(by: real) {
        passage.halt();
        entry = 1 - Math.min(Math.max(0, by), panelWidth) / panelWidth;
    }

    function letGo() {
        if (entry <= 0.5)
            close();
        else
            passage.arrive();
    }

    // Whether it shows a facet, from show() until it has gone: the facet's opener holds its open state meanwhile.
    function shows(index: int): bool {
        return open && currentIndex === index;
    }

    // Closes when that facet shows already, else shows it.
    function toggle(index: int, byPointer: bool) {
        if (open && !passage.leaving && currentIndex === index)
            close();
        else
            show(index, byPointer);
    }

    // While the panel is away a new facet is simply there as it comes: the facet does not slide in.
    function standOn(index: int) {
        facetHolder.shown = false;
        pivot.currentIndex = index;
        facetHolder.previousIndex = index;
        facetHolder.shown = true;
        pivot.rest();
    }

    // The first control of the facet in sight, else the pivot.
    function focusFirst(): Item {
        const first = pivot.nextItemInFocusChain(true);
        const target = first && holds(first) && first !== closeButton ? first : pivot;
        target.forceActiveFocus(Qt.TabFocusReason);
        return target;
    }

    // The control that holds the focus tells the panel of every key before its own handlers see it, also one it takes.
    function watchKeysOf(item: Item) {
        item.Keys.forwardTo = [keyHook];
    }

    // Focus that lands in the facet's scroll or a level brings its control whole into view, ring included (rekta.css:67–68:
    // focus never lands under what is pinned).
    function revealFocus(item: Item) {
        if (within(scroller, item) || within(levelHolder, item))
            Reveal.intoView(item, item.height, Geometry.focusRingReach);
    }

    function moveFocus(forward: bool) {
        const next = Window.activeFocusItem?.nextItemInFocusChain(forward);
        if (next && holds(next))
            next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason);
    }

    // What rises after the title as the panel comes in, from the top: the parts of the facet, and in place of those
    // covered by a level it comes in with, the level. A level opened or left meanwhile changes nothing, so that no part
    // jumps to another wave.
    function risingParts(): var {
        const facet = facets[currentIndex];
        const parts = (facet as Controls)?.risingParts() ?? (facet as Messages)?.risingParts() ?? [];
        const level = arrivingLevel;
        if (!level)
            return parts;
        return [...parts.filter(part => part.mapToItem(levelHolder, 0, 0).y < level.y), level];
    }

    function gone() {
        open = false;
        arrival.stand();
        closeLevels();
        // The focus goes back only to something that still shows (rekta.js:3287).
        if (memo.focused?.visible)
            memo.focused.forceActiveFocus();
        closed();
    }

    // Where the panel has gone or the facet changes: the level is gone at once, a tile growing back stands, and the focus
    // stays where it is.
    function closeLevels() {
        arrivingLevel = null;
        for (const child of levelHolder.children)
            (child as AreaLevel)?.close();
    }

    // A press in the room of the levels, at `at` in it: outside the open level it shrinks it back, but not while a list
    // chosen in place stands, as rekta.js guard() (:2240) does nothing then.
    function pressOutsideLevel(at: point) {
        const level = openLevel;
        if (!level || level.chosen || level.contains(level.mapFromItem(levelHolder, at)))
            return;
        level.leave();
    }

    function holds(item: Item): bool {
        return within(panel, item);
    }

    function within(ancestor: Item, item: Item): bool {
        for (let inside = item; inside; inside = inside.parent) {
            if (inside === ancestor)
                return true;
        }
        return false;
    }

    visible: open

    // Controls take their keys first; the rest go to the key layers (a tip's or a sheet's Escape, Ctrl+Z for an open
    // undo toast), and what no layer takes is the panel's.
    Keys.onPressed: event => {
        if (!open || KeyLayers.dispatch(event, Window.activeFocusItem))
            return;
        if (sheetOpen) {
            // The arrows do not walk the panel behind a sheet, and Tab stays the sheet's own.
            event.accepted = event.key === Qt.Key_Up || event.key === Qt.Key_Down;
            return;
        }
        if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Left) && within(openLevel, Window.activeFocusItem))
            openLevel.leave();
        else if (event.key === Qt.Key_Escape)
            close();
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up)
            moveFocus(event.key === Qt.Key_Down);
        else
            return;
        event.accepted = true;
    }

    // Whichever control holds the focus is watched for keys, also after the window's activation moves the focus to it,
    // and kept in view.
    Connections {
        target: sidePanel.open ? sidePanel.Window.window : null

        function onActiveFocusItemChanged() {
            const now = sidePanel.Window.window.activeFocusItem;
            // The window coming back sets the focus to null and again to the same control, which scrolls nothing.
            if (!now || now === memo.lastFocus)
                return;
            memo.lastFocus = now;
            // A focused row that went (its list built anew) can leave the focus on the panel's scope: it goes back into
            // the level that stands.
            // ponytail: to the level's first control, not to the new row of the same network or device; follow it there
            // should keyboard users miss it.
            if (now === sidePanel && sidePanel.openLevel) {
                sidePanel.openLevel.focusFirst();
                return;
            }
            sidePanel.watchKeysOf(now);
            sidePanel.revealFocus(now);
        }
    }

    Item {
        id: keyHook

        Keys.onPressed: event => {
            sidePanel.ringsHidden = false;
            event.accepted = false;
        }
    }

    QtObject {
        id: memo

        property Item focused
        property Item lastFocus
    }

    Passage {
        id: passage

        objectName: "passage"
        arriveTime: Tokens.durationLong
        leaveTime: Tokens.durationShort
        onGone: sidePanel.gone()
    }

    Rectangle {
        id: panel

        objectName: "panel"
        x: sidePanel.width - sidePanel.panelWidth + (passage.arriving ? 0 : sidePanel.shift)
        width: sidePanel.panelWidth
        height: sidePanel.height
        color: Tokens.color.bg
        Accessible.role: Accessible.Pane
        Accessible.name: sidePanel.titles[sidePanel.currentIndex] ?? ""

        // Touch only: a mouse drag selects or scrolls, it never sends the panel away.
        DragHandler {
            objectName: "swipe"
            target: null
            acceptedDevices: PointerDevice.TouchScreen
            yAxis.enabled: false
            enabled: sidePanel.open && !passage.leaving && !sidePanel.sheetOpen
            onActiveTranslationChanged: {
                if (active)
                    sidePanel.pull(activeTranslation.x);
            }
            onActiveChanged: {
                if (!active)
                    sidePanel.letGo();
            }
        }

        Item {
            objectName: "ground"
            width: parent.width
            height: parent.height
            // Nothing in it paints outside the panel, as a sheet cuts its content off at its padding box (rekta.css:1206,
            // :1241), not even a facet on its way in.
            clip: true

            // A place's strip, the nav level; at this width it takes the facet sizes (Pivot, compact).
            Pivot {
                id: pivot

                objectName: "pivot"
                x: Tokens.spaceM
                y: Tokens.spaceL
                // Clear of the close button, as a sheet's kicker is (rekta.css:1232).
                width: sidePanel.contentWidth - Tokens.touchTarget
                level: "nav"
                titles: sidePanel.titles
                placeWidth: sidePanel.contentWidth
                viewportHeight: sidePanel.height
                onCurrentIndexChanged: sidePanel.closeLevels()
            }

            // As wide as the ground, so the focus ring of a control at the content's edge is not cut off.
            Scroller {
                id: scroller

                objectName: "scroller"
                y: pivot.y + pivot.height
                width: parent.width
                // To the bottom edge: the sheet's padding there scrolls with its content (rekta.css:1206, :1240).
                height: parent.height - y
                contentWidth: width
                contentHeight: facetHolder.height + Tokens.spaceL
                // Under an open level the facet takes no focus, press or wheel, and a screen reader finds it unavailable.
                // ponytail: unavailable, not hidden, as Qt Quick has no inert and a hidden facet would close its levels and
                // its lists chosen in place; a screen reader's review still lists it. Hide it once those close on the panel
                // going rather than on hiding.
                enabled: sidePanel.openLevel === null
                interactive: contentHeight > height
                onContentYChanged: Tips.hide()
                clip: true

                Facets {
                    id: facetHolder

                    objectName: "facets"
                    x: Tokens.spaceM
                    width: sidePanel.contentWidth
                    height: (sidePanel.facets[currentIndex] as Item)?.implicitHeight ?? 0
                    currentIndex: pivot.currentIndex
                }
            }

            // Over the facet's scroll (`.rk-levels`, rekta.css:1262): each level on its own ground, and none past the
            // head while it grows out of a tile that shows only in part. It shows while no level stands, so
            // that a level to open can be measured here.
            Item {
                id: levelHolder

                objectName: "levels"
                y: scroller.y
                width: parent.width
                height: parent.height - y
                // Under a sheet the level takes no press: Qt hands the pointer handlers under the sheet's shading the
                // press all the same, and a row or the back row would act on it.
                enabled: !sidePanel.sheetOpen
                clip: true

                // What the level does not cover: a press there shrinks it back into its tile and does nothing else
                // (states.md:381–384; rekta.js guard(), :2237–2245). The facet under it is disabled, but Qt still hands a
                // disabled item's hover handlers the pointer.
                Item {
                    anchors.fill: parent
                    z: -1
                    visible: sidePanel.openLevel !== null

                    HoverHandler {
                        blocking: true
                    }

                    TapHandler {
                        acceptedButtons: Qt.AllButtons
                        onTapped: eventPoint => sidePanel.pressOutsideLevel(eventPoint.position)
                    }
                }
            }

            // `.rk-sheet-close { position: absolute; top: space-xs; right: space-xs }` (rekta.css:1231); last in the
            // focus chain, as in a sheet's form (forms.md:360), and under the facet's sheets.
            IconButton {
                id: closeButton

                objectName: "close"
                x: parent.width - Tokens.spaceXs - width
                y: Tokens.spaceXs
                icon: "close"
                label: "schließen"
                variant: "quiet"
                onClicked: sidePanel.close()
            }

            Item {
                id: sheetHolder

                objectName: "sheets"
                anchors.fill: parent
            }

            // The lists of the panel's selects, over its sheets and under its tip.
            Item {
                id: floats

                objectName: "floats"
                anchors.fill: parent
                z: Tokens.layerFloat
            }

            // The tip of any control in the panel's window, its sheets' and lists' included, over them all; it slides
            // with the panel. The view scrolling hides it, as a press does (rekta.js tips()).
            Tooltip {
                id: tip

                // Placed again when the facet's content changes its height (a second player comes, a display goes),
                // which moves the controls in it; a facet shorter than the view keeps its own height.
                readonly property real contentHeight: (sidePanel.facets[pivot.currentIndex] as Controls)?.contentHeight ?? 0
                readonly property var place: target && facetHolder.height + contentHeight >= 0 ? Placement.tip(parent.mapFromItem(target, 0, 0, target.width, target.height), Qt.size(width, height), area) : null

                objectName: "tip"
                area: Qt.size(parent.width, parent.height)
                x: place?.x ?? 0
                y: place?.y ?? 0
                side: place?.side ?? "above"
            }
        }
    }

    PanelArrival {
        id: arrival

        objectName: "picture"
        x: sidePanel.width - sidePanel.panelWidth + sidePanel.shift
        pictured: panel
        arriving: passage.arriving
        parts: sidePanel.risingParts
        headHeight: scroller.y
    }

    PressHidesTips {}
}
