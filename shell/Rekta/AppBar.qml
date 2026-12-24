pragma ComponentBehavior: Bound

import QtQuick

// The app bar (navigation.md, "App bar"; rekta.css:970–1043, :1628; rekta.js appbar(), :3110–3309): along the bottom,
// frosted glass, its controls 48px in every density. The middle takes the room the controls leave
// and gives it up first: it cuts its words, then is gone while "more" shows. Controls that still do not fit move into
// "more", the least important first, and its menu repeats their words. Pinned, the middle keeps its words up to half
// the bar and the controls make room. The glass is the bar's; the blur behind it is the host's.
//
// When a control widens, comes or goes, the others glide to their new places (motion.md, "Resize and re-flow"); one that
// goes, into "more" or for good, fades out first, and one that comes fades in once they have made room (motion.md,
// "Arriving, leaving").
//
// Away (under a full-screen window) it slides down out of sight, and comes back the same way: it leaves over
// duration-short and arrives over duration-moderate (rekta.css:1032).
//
// A `centre` item stands in the middle of the bar; what comes before it holds the leading side, what comes after it the
// trailing side, and nothing runs under it. Without one the bar is a single row, as on the web. Other items are left
// where they are. The running things (`running`) stand against the centre item's leading edge, `gap` apart; with it they
// are one unit that stands in the middle of the bar. The first running thing moves the centre item half the group's
// width, with its gap, towards the trailing side, the last one leaving moves it back, and the unit glides like anything
// that re-flows (navigation.md:387–408, :550–572; behaviour.md:1107–1149; rekta.js twoSides() :3164, settle() :3242–3254).
//
// The status words (`AppBarStatus`) never move into "more", as the live state never does in Rekta (navigation.md,
// "When the bar is full"); on their side the middle and the other controls give way to them first, then the words give
// up places, down to a single "+N".
Rectangle {
    id: bar

    // The focus ring travels within it (KeyboardHand).
    readonly property bool ringGroup: true

    // The controls, the middle and the centre item, in their order along the bar.
    default property alias content: strip.data
    // One of the content items, centred in the bar.
    property Item centre: null
    // Sideways (the viewport wide and tall enough) the bar takes desktop padding (rekta.css:1626–1628).
    property real viewportHeight: Window.height
    // The window "more" has to fit in; the bar runs along its bottom.
    property size area: Qt.size(Window.width, Window.height)
    // The least room kept free in the middle of the bar, for a display that takes the unit's place for a moment.
    property real centreReserve: 0
    // The running things, those in "more" or on their way out too, and the centre item, in their order: what a display in
    // the middle of the bar takes the place of.
    readonly property list<AppBarButton> unitItems: order >= 0 ? Array.from(strip.children).map(item => item as AppBarButton).filter(item => item !== null && (item === centre || item.running)) : []
    // Out of sight below the window's bottom edge.
    property bool away: false
    // While it slides away or back; a host keeps its window until it is out of sight.
    readonly property bool sliding: slide.entry !== (away ? 0 : 1)
    // Glass is the ground under more contrast, less transparency and on the black ground: the bar then shows its edge toward
    // the page, drawn inside its top (rekta.css:1783–1807); on glass its blur parts it (layout.md:130–133).
    readonly property bool edged: Tokens.moreContrast || Tokens.reducedTransparency || (Tokens.theme === "dark" && Tokens.ground === "black")
    readonly property real padding: Prefs.sizeClass(width, viewportHeight) === "sideways" ? Tokens.spaceXl : Tokens.spaceM
    readonly property real gap: Tokens.spaceXs
    readonly property var plan: layoutPlan()
    readonly property AppBarStatus statusItem: statusWords()
    readonly property alias more: moreButton
    readonly property alias menu: moreMenu
    // While a control fades out of the bar: the rest wait with their gliding until it has gone.
    readonly property bool settling: buttons().some(control => control.fading)
    // While the controls glide to their new places.
    readonly property bool gliding: motion.running
    readonly property alias reflow: motion
    // Raised by content that moves its items among themselves, as a Repeater does on a model's move or insert: Qt tells
    // that as no change of the children (an inserted item is the last child first, then takes its place), and the bar
    // lays out again by it.
    property int order: 0
    // True once the bar has laid itself out; before that nothing glides or fades.
    property bool ready: false
    // The room the bar last laid itself out in (roomKey()).
    property string laidOutIn: ""
    // Where the menu rises, in the bar's coordinates: above "more" at the trailing edge (rekta.css:1039–1043).
    readonly property var menuPlace: floatPlace(moreButton, Qt.size(moreMenu.width, moreMenu.height))

    // Where a floating surface of one of the bar's controls goes, in the bar's coordinates (Placement.float in `area`).
    function floatPlace(control: Item, size: size, align = "start"): var {
        const top = area.height - height;
        const place = Placement.float(Qt.rect(control.x, top + control.y, control.width, control.height), size, area, align);
        return { x: place.x, y: place.y - top, side: place.side };
    }

    // The rect, in the bar's coordinates, that holds every place floatPlace gives a surface of `control` up to
    // `largest`. Placement.float is monotonic in each size, so the extremes and the widest surface that still opens from
    // the control's leading edge are enough.
    function floatSpan(control: Item, largest: size, align = "start"): rect {
        const fitting = Math.min(largest.width, area.width - Tokens.spaceM - control.x);
        let left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity;
        for (const width of [Math.min(Geometry.floatMinWidth, largest.width), Math.max(1, fitting), largest.width]) {
            for (const height of [1, largest.height]) {
                const place = floatPlace(control, Qt.size(width, height), align);
                left = Math.min(left, place.x);
                top = Math.min(top, place.y);
                right = Math.max(right, place.x + width);
                bottom = Math.max(bottom, place.y + height);
            }
        }
        return Qt.rect(left, top, right - left, bottom - top);
    }

    // Where the tooltip of one of the bar's controls goes, in the bar's coordinates (Placement.tip in `area`).
    function tipPlace(control: Item, size: size): var {
        return tipPlaceAt(control.mapToItem(bar, 0, 0), control, size);
    }

    // The same for a control in a window of its own (a popup), which stands at `origin` in the bar's coordinates.
    function popupTipPlace(control: Item, size: size, origin: point): var {
        const inWindow = control.mapToItem(null, 0, 0);
        return tipPlaceAt(Qt.point(origin.x + inWindow.x, origin.y + inWindow.y), control, size);
    }

    function tipPlaceAt(at: point, control: Item, size: size): var {
        const top = area.height - height;
        const place = Placement.tip(Qt.rect(at.x, top + at.y, control.width, control.height), size, area);
        return { x: place.x, y: place.y - top, side: place.side };
    }

    // Which of `windows`, each `{ window, place }` (a QQuickWindow and, for a popup, where it stands in the bar's
    // coordinates), holds the control; null when none does.
    function tipWindow(control: Item, windows: var): var {
        const window = control.Window.window;
        return window ? windows.find(entry => entry.window === window) ?? null : null;
    }

    // The leading and trailing side around the centre item, or the whole bar; "more" ends the last. `group` is the
    // running things before the centre item: they stand in its unit, not on the leading side.
    function regions(): var {
        const children = order >= 0 ? Array.from(strip.children) : [];
        const items = children.filter(item => item === centre || (item as AppBarButton)?.present === true || (item as AppBarMiddle) !== null || (item as AppBarStatus)?.present === true);
        const at = centre ? items.indexOf(centre) : -1;
        if (at < 0)
            return [{ items, group: [], packEnd: false, more: true }];
        const group = items.slice(0, at).filter(item => (item as AppBarButton)?.running === true);
        return [
            { items: items.slice(0, at), group, packEnd: false, more: false },
            { items: items.slice(at + 1), group, packEnd: true, more: true }
        ];
    }

    function rowWidth(items: var): real {
        return items.reduce((sum, item) => sum + widthOf(item), 0) + gap * Math.max(0, items.length - 1);
    }

    // The running things of `group` that did not move into "more", with the centre item: the unit in the middle of the
    // bar, from `start`. The room from `left` on is the unit's own, or what a wider display asks for around it.
    function unit(group: var, moved: var): var {
        const runs = group.filter(item => !moved.includes(item));
        const own = rowWidth(runs.concat([centre]));
        const wide = Math.max(own, centreReserve);
        return { runs, own, start: Math.round((width - own) / 2), width: wide, left: Math.round((width - wide) / 2) };
    }

    // Moving a control into "more" makes room, but a running thing makes none while a display wider than the unit asks for
    // its room whatever runs.
    function makesRoom(control: Item, region: var, moved: var): bool {
        return !region.group.includes(control) || unit(region.group, moved).own > centreReserve;
    }

    // The room of a side: from the padding to a gap before the unit, or from a gap after it to the padding. A bar
    // without a centre item is one side.
    function span(region: var, moved: var): var {
        if (!centre)
            return { start: padding, end: width - padding };
        const stand = unit(region.group, moved);
        return region.packEnd ? { start: stand.left + stand.width + gap, end: width - padding } : { start: padding, end: stand.left - gap };
    }

    function shows(item: Item, moved: var, moreShown: bool): bool {
        const middle = item as AppBarMiddle;
        if (middle)
            return middle.present && (middle.pinned || !middleGivesWay(moved, moreShown));
        return !moved.includes(item);
    }

    // The unpinned middle gives way while "more" shows; around a centre item only while the leading side has given a
    // control away: a full trailing side leaves it alone (navigation.md, "A control in the middle").
    function middleGivesWay(moved: var, moreShown: bool): bool {
        if (!centre)
            return moreShown;
        const order = Array.from(strip.children);
        return moved.some(item => order.indexOf(item) < order.indexOf(centre));
    }

    // The room an item needs at least: the middle gives all of it up, unless pinned; the status words take what their limit
    // lets them.
    function least(item: Item, statusLimit: int): real {
        const status = item as AppBarStatus;
        if (status)
            return status.widthAt(statusLimit);
        const middle = item as AppBarMiddle;
        if (!middle)
            return item.implicitWidth;
        return middle.pinned ? Math.min(middle.implicitWidth, Geometry.appBarPinnedShare * width) : 0;
    }

    function fits(region: var, moved: var, moreShown: bool, statusLimit: int): bool {
        // Around a centre item the unpinned middle only takes what the leading side leaves, its gap too (rekta.js twoSides()).
        const shown = region.items.filter(item => shows(item, moved, moreShown) && !region.group.includes(item) && !(centre && (item as AppBarMiddle)?.pinned === false));
        const widths = shown.map(item => least(item, statusLimit));
        if (moreShown && region.more)
            widths.push(moreButton.implicitWidth);
        const needed = widths.reduce((sum, w) => sum + w, 0) + gap * Math.max(0, widths.length - 1);
        const room = span(region, moved);
        // Half a pixel for rounding, like rekta.js's fits().
        return needed <= room.end - room.start + 0.5;
    }

    // The unit leaves the trailing side less room than "more", which that side can always shrink to, needs: the running
    // things give way for it (rekta.js twoSides() floor(), :3190–3196).
    function crowdsTrailing(sides: var, moved: var): bool {
        const trailing = sides[sides.length - 1];
        if (!centre || !trailing.packEnd || !trailing.items.some(item => (item as AppBarButton)?.present === true))
            return false;
        const room = span(trailing, moved);
        return room.end - room.start < moreButton.implicitWidth;
    }

    // Least important first; among equals, from the end (rekta.js appbar()).
    function candidates(): var {
        const controls = Array.from(strip.children).filter(item => item !== centre && (item as AppBarButton)?.present === true);
        return controls.map((control, i) => ({ control, i })).sort((a, b) => a.control.priority - b.control.priority || b.i - a.i).map(entry => entry.control);
    }

    // Which controls move into "more", and whether it shows. Each side gives its own way (giveWay()). When a side's
    // controls have all gone and the status words still do not fit, they give up words, down to one count of them.
    function layoutPlan(): var {
        const sides = regions();
        const most = statusWords()?.most ?? 0;
        const moved = [];
        const more = sides.reduce((shown, region) => giveWay(region, sides, moved, shown, most), false);
        // ponytail: with the readout in the centre (centreReserve) below about 330 px not even "+N" fits on the leading
        // side and it overlaps the clock; hide the words then, or let the bar scroll them, once a bar that narrow matters.
        let limit = most;
        while (limit > 0 && !sides.every(region => fits(region, moved, more, limit)))
            limit--;
        const order = Array.from(strip.children);
        return { sides, moved: moved.sort((a, b) => order.indexOf(a) - order.indexOf(b)), more, statusLimit: limit };
    }

    // A side moves its own controls into `moved`, the least important first, until it fits: moving one of the other
    // side's would not help; the running things also go while the unit crowds the trailing side. "more" shows once a
    // control has moved or the side it ends does not fit; returns whether it does.
    function giveWay(region: var, sides: var, moved: var, moreShown: bool, statusLimit: int): bool {
        let more = moreShown || (region.more && !fits(region, moved, false, statusLimit));
        for (const control of candidates().filter(control => region.items.includes(control))) {
            if (fits(region, moved, more, statusLimit) && !(region.group.includes(control) && crowdsTrailing(sides, moved)))
                break;
            if (!makesRoom(control, region, moved))
                continue;
            moved.push(control);
            more = true;
        }
        return more;
    }

    function statusWords(): AppBarStatus {
        return Array.from(strip.children).map(item => item as AppBarStatus).find(item => item !== null) ?? null;
    }

    // Before the middle the items pack from the start, after it to the end, also while it has given way; the middle
    // takes what is left. A side without one packs to its start, the trailing side to its end. Adds where each goes to
    // `targets`; the running things stand in the unit (placeUnit()).
    function place(region: var, targets: var) {
        const room = span(region, plan.moved);
        const at = region.items.findIndex(item => (item as AppBarMiddle) !== null);
        const split = at >= 0 ? at : region.packEnd ? 0 : region.items.length;
        const visible = items => items.filter(item => item !== region.items[at] && !region.group.includes(item) && shows(item, plan.moved, plan.more));
        const after = visible(region.items.slice(split));
        if (plan.more && region.more)
            after.push(moreButton);
        let start = room.start;
        for (const item of visible(region.items.slice(0, split))) {
            put(targets, item, start, widthOf(item));
            start += widthOf(item) + gap;
        }
        let end = room.end;
        for (const item of after.reverse()) {
            end -= widthOf(item);
            put(targets, item, end, widthOf(item));
            end -= gap;
        }
        if (at >= 0 && shows(region.items[at], plan.moved, plan.more))
            fill(targets, region.items[at] as AppBarMiddle, start, end);
    }

    // The status words' room is read from their slots: the bar lays out as soon as they are present, which may be before
    // their implicitWidth has followed the same change.
    function widthOf(item: Item): real {
        return (item as AppBarStatus)?.occupied() ?? item.implicitWidth;
    }

    function fill(targets: var, middle: AppBarMiddle, start: real, end: real) {
        const room = Math.max(0, end - start);
        put(targets, middle, start, middle.pinned ? Math.min(middle.implicitWidth, Geometry.appBarPinnedShare * width, room) : room);
    }

    // Centred across the bar, as `align-items: center` does; the status words follow their row.
    function put(targets: var, item: Item, x: real, itemWidth: real) {
        targets.push({ item, x, width: itemWidth, y: Math.round((height - item.height) / 2) });
        const status = item as AppBarStatus;
        if (status)
            targets.push(...status.places(x));
    }

    // The room the bar lays out in; the controls glide only while it stays as it is. The centre item, or what stands in
    // its place, widening is a control widening: its neighbours glide aside.
    function roomKey(): string {
        return JSON.stringify([width, height, padding]);
    }

    // Every control but the centre, the status words among them, also those that are not present yet, so that one that
    // comes later fades in too.
    function buttons(): var {
        return Array.from(strip.children).concat([moreButton], statusWords()?.controls() ?? []).filter(item => item !== centre && (item as AppBarButton) !== null);
    }

    // What changes at once: what goes, into "more" or for good, starts fading out; the middle and the words follow the
    // plan. Once nothing fades any more, the rest glide to their places; what comes waits unseen where it will rest until
    // they have made room, then fades in, so nothing lies over anything (motion.md, "Arriving, leaving"). A change of the
    // bar's room, such as the window's width, lays out at once: what that change brings comes and goes without a
    // fade, what comes or goes after it fades again.
    function apply() {
        const room = roomKey();
        const still = ready && room === laidOutIn;
        buttons().forEach(control => (control.animated = still));
        arrange(room, still);
        buttons().forEach(control => (control.animated = ready));
    }

    function arrange(room: string, still: bool) {
        for (const item of plan.sides.reduce((items, region) => items.concat(region.items), [])) {
            const middle = item as AppBarMiddle;
            if (middle)
                middle.visible = shows(middle, plan.moved, plan.more);
        }
        for (const control of buttons())
            control.overflowed = control === moreButton ? !plan.more : plan.moved.includes(control);
        const words = statusWords();
        if (words)
            words.limit = plan.statusLimit;
        // The words are counted a moment after they change, and the bar lays out with them once they are.
        if (words && !words.counted(plan.statusLimit))
            return;
        // A control may have gone before its fade began, as when the bar hears of the change first.
        if (!settling && !buttons().some(control => control.leavingUnfaded())) {
            layOut(still);
            laidOutIn = room;
        }
        // One held for a glide stays held through a newer one that starts before it ends.
        buttons().forEach(control => (control.held = !motion.known.includes(control) || (gliding && control.held)));
    }

    // Every floating surface a control of the bar has open closes once the press has reached what it landed on. A press
    // at `at` on the control that opened one is that control's second press; with no popup over the bar to take it, as
    // while a surface waits unseen, the bar sees that press first.
    function dismissFloats(at: point) {
        const controls = buttons().concat([centre]).filter(control => (control as AppBarButton) !== null);
        const pressed = controls.find(control => control.visible && control.contains(mapToItem(control, at)));
        controls.forEach(control => {
            const surface = (control as AppBarButton).opens;
            if (surface?.open)
                surface.dismiss(pressed?.surfaces.includes(surface) ? "second-press" : "press-on-bar");
        });
    }

    // The others have made room: what waited for them fades in.
    function release() {
        buttons().forEach(control => (control.held = !motion.known.includes(control)));
    }

    // The running things in their order, then the centre item: one unit in the middle of the bar.
    function placeUnit(targets: var) {
        if (!centre)
            return;
        const stand = unit(plan.sides[0].group, plan.moved);
        let x = stand.start;
        for (const run of stand.runs) {
            put(targets, run, x, widthOf(run));
            x += widthOf(run) + gap;
        }
        put(targets, centre, x, centre.implicitWidth);
    }

    function layOut(glide: bool) {
        const targets = [];
        plan.sides.forEach(region => place(region, targets));
        placeUnit(targets);
        motion.show(targets, glide);
    }

    implicitHeight: Tokens.appbarHeight
    z: Tokens.layerAppbar
    color: Tokens.color.glass
    transform: Translate {
        y: (1 - slide.entry) * bar.height
    }
    Accessible.role: Accessible.ToolBar
    Accessible.name: "app bar"

    onPlanChanged: apply()
    onAwayChanged: {
        if (away)
            slide.leave();
        else
            slide.arrive();
    }

    Passage {
        id: slide

        objectName: "slide"
        arriveTime: Tokens.durationModerate
        leaveTime: Tokens.durationShort
    }

    // The status words change without the plan, as a fading word goes; the bar lays them out with the rest.
    Connections {
        target: bar.statusItem

        function onSlotsChanged() {
            Qt.callLater(bar.apply);
        }
    }
    onHeightChanged: apply()
    onSettlingChanged: {
        if (!settling)
            Qt.callLater(apply);
    }
    Component.onCompleted: {
        // A bar made away starts there.
        slide.halt();
        slide.entry = away ? 0 : 1;
        apply();
        ready = true;
        laidOutIn = roomKey();
        buttons().forEach(control => (control.animated = true));
    }

    Reflow {
        id: motion

        frame: bar
    }

    // Only a glide that has ended: one stopped for a newer change goes on from where it showed.
    Connections {
        target: motion.run

        function onFinished() {
            bar.release();
        }
    }

    Hairline {
        objectName: "edge"
        width: bar.width
        visible: bar.edged
    }

    Item {
        id: strip

        anchors.fill: parent
    }

    AppBarButton {
        id: moreButton

        objectName: "more"
        icon: "more"
        text: "mehr"
        overflowed: true
        opens: moreMenu
        opensForMoved: bar.plan.moved.map(control => control.opens)

        onClicked: {
            if (moreMenu.open)
                moreMenu.close(true);
            else
                moreMenu.openAt(0);
        }
    }

    Menu {
        id: moreMenu

        objectName: "moreMenu"
        control: moreButton
        area: bar.area
        x: bar.menuPlace.x
        y: bar.menuPlace.y
        side: bar.menuPlace.side

        onChosen: item => (item as MovedControl)?.modelData.click()

        Repeater {
            model: bar.plan.moved

            delegate: MovedControl {}
        }
    }

    // A press on the bar lies outside the surfaces its controls opened, and the compositor leaves a popup open for a
    // press in the window it belongs to, so the bar closes them itself (states.md, "Floating surfaces": a click outside
    // closes).
    InputWatch {
        onPressed: at => bar.dismissFloats(at)
    }

    // A control in "more" repeats its words and its reason; choosing it presses the control.
    component MovedControl: MenuItem {
        required property AppBarButton modelData

        text: modelData.words
        disabledReason: modelData.disabledReason
    }
}
