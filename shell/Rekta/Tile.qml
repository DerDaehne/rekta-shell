import QtQuick
import "Status.js" as Status

// A tile (tiles.md; rekta.css:123–142, :236–246): its whole area is one fill, and the fill is its status. It opens
// something or it only informs; it never changes data. A tile that opens nudges back where it is pressed, by up to
// tile-tilt, and shrinks to tile-press-scale (motion.md, "Press"; rekta.js press()). Its content sits at the bottom.
// It builds in when its place arrives (motion.md, "Tiles building in"), and news() shows what is new (TileNews).
Item {
    id: tile

    // info | success | warning | error, or "" for none (the neutral surface)
    property string status: ""
    // The word that spells the status out, top right (tiles.md, "Status word").
    property string word: status !== "" ? Status.word(status) : ""
    // True for a tile that opens a place or a sheet; false for one that only informs.
    property bool opens: false
    property int columns: 1
    property int rows: 1
    // How its place arrives (behaviour.md, `data-rk-arriving`), set by the place: "arriving" builds the tile in,
    // "turned" does not (the turn was the arrival; sparklines still draw in), "" once the arrival is over.
    property string arrival: ""
    // Its place in the build-in order; from the fourth on they rise together.
    property int buildIndex: 0
    // True while its live region holds still: news waits (live.md, "Holding still").
    property bool held: false
    // The part that peeks with news, as a page marks one `data-rk-peek` (rekta.js:4711; behaviour.md:242): a count.
    // Without one, the first visible stat peeks.
    property TextRole peekPart: null
    // On a status fill only the primary text colour clears AA; Status.secondaryInk() reads this (rekta.css:83–85).
    readonly property bool statusFill: status !== ""
    // A place turn keeps the tile that opened the next place pressed until it turns away (rekta.js turn.leave()).
    property bool kept: false
    // Whether the pointer was over the tile when its press was kept: it keeps the tint while the place leaves (rekta.js:633).
    property bool hoverKept: false
    // It has a context menu (collections.md, "Context menus"): a right click, a long press on touch and Shift+F10 or the
    // context-menu key ask for it through menuAsked, and none of them presses the tile.
    property bool hasMenu: false
    // A part of a running place turn: it acts on a press without sinking, as rekta.js press() shows no press while
    // turn.running; the turn that the press starts sinks it in its centre (keepPressed).
    // ponytail: set per part, so a tile that has landed sinks while others still turn (rekta.js asks one global
    // turn.running); have PlaceTurn set it on every tile of both places if that shows.
    property bool turning: false
    readonly property bool pressed: press.held || kept
    // The pointer is over the tile, over any part of it.
    readonly property bool hovered: hover.hovered
    // Where it was pressed, -1 to 1 from the centre; 0 0 for the keyboard.
    readonly property real pressX: press.x
    readonly property real pressY: press.y
    // How far it has sunk, 0 to 1, eased like a CSS transition: in over duration-press, back over duration-short.
    // Not bound to `pressed`, or sink moves before the Behavior's duration does and lets go in duration-press.
    property real sink: (press.held || kept) ? 1 : 0
    // The tilt the sink has reached, in degrees; none under reduced motion, where a press only shrinks (rekta.css:1690).
    readonly property real tiltX: Tokens.reducedMotion ? 0 : -pressY * sink * Tokens.tileTilt
    readonly property real tiltY: Tokens.reducedMotion ? 0 : pressX * sink * Tokens.tileTilt
    readonly property real pressScale: 1 - sink * (1 - Tokens.tilePressScale)
    default property alias content: column.data
    // How much of its content shows, its fill aside: Presence hides it while a resized tile scales. Parts a tile places
    // itself take it too.
    property real contentOpacity: 1
    // Its fill, the colour of its status, turning to a new one over duration-short.
    property color fillColor: {
        switch (status) {
        case "info":
            return Tokens.color.statusInfoTile;
        case "success":
            return Tokens.color.statusSuccessTile;
        case "warning":
            return Tokens.color.statusWarningTile;
        case "error":
            return Tokens.color.statusErrorTile;
        default:
            return Tokens.color.surface;
        }
    }
    // A fill laid over its own while that one turns into it: the level's ground as an opener tile grows back (Grow).
    property color fillFrom: "transparent"
    // The content patterns it shows, the status word among them (tiles.md, "Tile content patterns").
    readonly property int patterns: {
        let count = word !== "" ? 1 : 0;
        for (const item of column.children) {
            if (item.visible && ((item as Stat) || (item as Sparkline) || (item as Progress) || (item as TileMessage)))
                count++;
        }
        return count;
    }

    // A place change turns a tile as one part (motion.md, "Place change").
    readonly property bool turnsWhole: true

    signal activated
    // Where the menu goes, in the tile: at the pointer or the finger, or below the tile's leading edge for the keys.
    signal menuAsked(point at)

    // Keeps the press until the place turn takes the tile away; one activated without a press sinks now, in its
    // centre (rekta.js turn.leave()). Returns how long it still sinks, in ms.
    function keepPressed(): real {
        if (!press.held)
            press.start(0, 0);
        hoverKept = hover.hovered;
        kept = true;
        return Math.max(0, Tokens.durationPress - (Date.now() - press.since));
    }

    // A tile combines at most two or three patterns; past that it has become a page that needs its own screen.
    function warnIfCrowded() {
        if (patterns > 3)
            console.warn(`Tile: ${patterns} content patterns; a tile combines at most two or three, more needs a place of its own (tiles.md)`);
    }

    // Live tile news: kind "peek" for a new number, "flip" for a new status, "" for a continuous reading; change()
    // makes the change at the moment the motion needs it.
    function news(kind: string, change: var) {
        liveNews.tell(kind, change);
    }

    // Only an arriving place builds in: never after a turn, never for new live data. Each tile rises duration-greet after
    // the one before it, from the fourth on all together (rekta.css:131–139).
    function followArrival() {
        if (arrival !== "arriving") {
            buildInRun.complete();
            return;
        }
        buildIn.rise = 0;
        buildIn.fade = 0;
        buildInRun.restart();
    }

    onPatternsChanged: warnIfCrowded()
    onArrivalChanged: followArrival()
    Component.onCompleted: followArrival()

    implicitWidth: columns * Tokens.tileUnit + (columns - 1) * Tokens.spaceS
    implicitHeight: rows * Tokens.tileUnit + (rows - 1) * Tokens.spaceS
    opacity: buildIn.fade
    // A peek's old number leaves through the tile's edge.
    clip: liveNews.peeking
    activeFocusOnTab: opens
    Accessible.role: opens ? Accessible.Button : Accessible.Grouping
    Accessible.description: word
    Accessible.onPressAction: {
        if (opens)
            activated();
    }

    Behavior on sink {
        NumberAnimation {
            duration: tile.pressed ? Tokens.durationPress : Tokens.durationShort
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }
    }

    // translateY(build-in rise) perspective(turnstile-perspective) rotateX(-py · tilt + flip) rotateY(px · tilt)
    // scale(press-scale) around the centre (rekta.css:230, :236–237), flattened to the item's plane as Qt's own
    // Rotation does.
    transform: Matrix4x4 {
        matrix: {
            const rad = Math.PI / 180;
            const ax = (tile.tiltX + liveNews.flipAngle) * rad;
            const ay = tile.tiltY * rad;
            const s = tile.pressScale;
            const cx = tile.width / 2;
            const cy = tile.height / 2;
            const toCentre = Qt.matrix4x4(1, 0, 0, -cx, 0, 1, 0, -cy, 0, 0, 1, 0, 0, 0, 0, 1);
            const back = Qt.matrix4x4(1, 0, 0, cx, 0, 1, 0, cy + (1 - buildIn.rise) * Tokens.arriveDistance, 0, 0, 1, 0, 0, 0, 0, 1);
            const perspective = Qt.matrix4x4(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, -1 / Tokens.turnstilePerspective, 1);
            const rotateX = Qt.matrix4x4(1, 0, 0, 0, 0, Math.cos(ax), -Math.sin(ax), 0, 0, Math.sin(ax), Math.cos(ax), 0, 0, 0, 0, 1);
            const rotateY = Qt.matrix4x4(Math.cos(ay), 0, Math.sin(ay), 0, 0, 1, 0, 0, -Math.sin(ay), 0, Math.cos(ay), 0, 0, 0, 0, 1);
            const scale = Qt.matrix4x4(s, 0, 0, 0, 0, s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1);
            const turned = back.times(perspective).times(rotateX).times(rotateY).times(scale).times(toCentre);
            // z passes through, as under Qt's Rotation: Qt's curve renderer (Icon) and distance-field text scale by
            // the root of the determinant, and with z dropped it is 0: icons vanish and text smears.
            turned.m33 = 1;
            return turned;
        }
    }

    // A status change glides; a fill laid over it follows its own curve, frame by frame.
    Behavior on fillColor {
        ColorAnimation {
            duration: Tokens.durationShort
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeBase
        }
    }

    Rectangle {
        objectName: "fill"
        anchors.fill: parent
        radius: Tokens.radiusTile
        color: Qt.tint(tile.fillColor, tile.fillFrom)

        // Hover tints a tile that opens, at once. ponytail: Rekta's fades over duration-short (rekta.css:129, :1478); take that.
        Rectangle {
            objectName: "tint"
            anchors.fill: parent
            radius: parent.radius
            visible: tile.opens && (hover.hovered || (tile.kept && tile.hoverKept))
            color: Tokens.color.hover
        }

        // Under more contrast the frame and the word carry the status, not the calm fill alone (colour.md, "More
        // contrast, less transparency").
        Rectangle {
            objectName: "statusFrame"
            anchors.fill: parent
            radius: parent.radius
            visible: Tokens.moreContrast && tile.status !== ""
            color: "transparent"
            border.width: Geometry.tileStatusFrame
            border.color: Status.mark(tile.status, Tokens.color, "transparent")
        }
    }

    Column {
        id: column

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Geometry.tilePadding
        spacing: Tokens.spaceS
        opacity: tile.contentOpacity
    }

    TileNews {
        id: liveNews

        objectName: "news"
        anchors.fill: parent
        content: column
        marked: tile.peekPart
        held: tile.held
    }

    Text {
        objectName: "word"
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Geometry.tileWordTop
        anchors.rightMargin: Geometry.tileWordRight
        visible: text !== ""
        opacity: tile.contentOpacity
        text: tile.word
        font.family: Tokens.fontSans
        font.features: Typeface.features
        font.pixelSize: Tokens.fontSizeXs
        font.weight: Tokens.fontWeightSemibold
        color: Tokens.color.textPrimary
    }

    // On a fill the ring sits inside in the text colour (rekta.css:141).
    FocusRing {
        onFill: true
        ink: Tokens.color.textPrimary
        shown: tile.activeFocus
    }

    HoverHandler {
        id: hover

        enabled: tile.opens
        cursorShape: Qt.PointingHandCursor
    }

    function asksForMenu(event: KeyEvent): bool {
        return hasMenu && (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)));
    }

    Keys.onPressed: event => {
        if (asksForMenu(event)) {
            event.accepted = true;
            menuAsked(Qt.point(Math.min(Geometry.contextMenuAtX, width / 2), Math.min(height, Geometry.contextMenuAtY)));
            return;
        }
        if (!opens || (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Space))
            return;
        event.accepted = true;
        if (event.isAutoRepeat)
            return;
        press.armed = true;
        if (!turning)
            press.start(0, 0);
        // Enter acts as it goes down, the space bar as it comes up, as a link and a button do.
        if (event.key !== Qt.Key_Space)
            activated();
    }
    Keys.onReleased: event => {
        if (!opens || (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Space) || event.isAutoRepeat)
            return;
        event.accepted = true;
        if (event.key === Qt.Key_Space && press.armed)
            activated();
        press.release(false);
    }

    // Enter may open something that takes the focus; the press still plays out, as rekta.js lets go on any keyup
    // and no sooner than duration-press.
    onActiveFocusChanged: {
        if (!activeFocus)
            press.release(false);
    }

    // The press, after rekta.js press() (:302–377): a mouse presses at once, a finger after tap-delay; moving past the
    // slop gives up; a quick tap still shows the whole sink, since the press lets go no sooner than duration-press.
    QtObject {
        id: press

        objectName: "press"
        property bool held: false
        // A key went down on the tile and has not come up.
        property bool armed: false
        property real x: 0
        property real y: 0
        property double since: 0

        function start(px: real, py: real) {
            letGo.stop();
            x = px;
            y = py;
            since = Date.now();
            held = true;
        }

        function release(now: bool) {
            armed = false;
            const wait = now ? 0 : Math.max(0, Tokens.durationPress - (Date.now() - since));
            if (wait === 0) {
                letGo.stop();
                held = false;
                return;
            }
            letGo.interval = wait;
            letGo.restart();
        }
    }

    // Building in (rekta.css:136–138, :230–231): the tile rises arrive-distance over duration-long and fades up over
    // duration-short, both on ease-landing, quick at first and settling long. Before its turn comes it waits unseen, as
    // the CSS animations fill backwards.
    QtObject {
        id: buildIn

        objectName: "buildIn"
        property real rise: 1
        property real fade: 1
    }

    SequentialAnimation {
        id: buildInRun

        objectName: "buildInRun"

        PauseAnimation {
            duration: Math.min(tile.buildIndex, Geometry.greetSteps) * Tokens.durationGreet
        }
        ParallelAnimation {
            NumberAnimation {
                target: buildIn
                property: "rise"
                from: 0
                to: 1
                duration: Tokens.durationLong
                easing.type: Easing.Bezier
                easing.bezierCurve: Tokens.easeLanding
            }
            NumberAnimation {
                target: buildIn
                property: "fade"
                from: 0
                to: 1
                duration: Tokens.durationShort
                easing.type: Easing.Bezier
                easing.bezierCurve: Tokens.easeLanding
            }
        }
    }

    Timer {
        id: letGo

        onTriggered: press.held = false
    }

    // A long press on touch opens the menu at the finger; the release after it starts nothing (rekta.js contextMenu()).
    Timer {
        id: longPress

        objectName: "longPress"
        interval: Tokens.durationLongPress
        onTriggered: {
            area.swallow = true;
            tile.menuAsked(Qt.point(area.start.x - Tokens.spaceM, area.start.y - Tokens.spaceM));
        }
    }

    Timer {
        id: tapDelay

        interval: Tokens.durationTapDelay
        onTriggered: area.pressAtStart()
    }

    // While pressed, the hit area reaches space-m past the tile, so a release on an edge that sank away still lands
    // (rekta.css:240–244). A press there before the tile is pressed belongs to whatever lies beneath. A scroller around
    // the tile may take a drag over, as a page scrolls under a finger; the press then gives up.
    MouseArea {
        id: area

        objectName: "area"
        property point start
        // Where it began in the window: the way a pointer has gone is counted on the screen, as rekta.js counts it in
        // client coordinates (:348, :3593), never on the tile that shrinks and tilts under it as it sinks.
        property point startInWindow
        property bool touch: false
        property bool moved: false
        // A long press opened the menu: its release does not activate.
        property bool swallow: false

        function pressAtStart() {
            if (tile.turning)
                return;
            press.start(Math.max(-1, Math.min(1, (start.x - Tokens.spaceM) / tile.width * 2 - 1)), Math.max(-1, Math.min(1, (start.y - Tokens.spaceM) / tile.height * 2 - 1)));
        }

        // To a millionth of a pixel: mapping back through the turn of the sunk tile adds float noise at the slop.
        function wayTo(x: real, y: real): real {
            const at = mapToItem(null, x, y);
            return Math.round(Math.hypot(at.x - startInWindow.x, at.y - startInWindow.y) * 1e6) / 1e6;
        }

        anchors.fill: parent
        anchors.margins: -Tokens.spaceM
        enabled: tile.opens
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onPressed: mouse => {
            const inside = mouse.x >= Tokens.spaceM && mouse.x <= width - Tokens.spaceM && mouse.y >= Tokens.spaceM && mouse.y <= height - Tokens.spaceM;
            const right = mouse.button === Qt.RightButton;
            if (!inside || (right && !tile.hasMenu)) {
                mouse.accepted = false;
                return;
            }
            if (right) {
                tile.menuAsked(Qt.point(mouse.x - Tokens.spaceM, mouse.y - Tokens.spaceM));
                return;
            }
            start = Qt.point(mouse.x, mouse.y);
            startInWindow = mapToItem(null, mouse.x, mouse.y);
            touch = mouse.source !== Qt.MouseEventNotSynthesized;
            moved = false;
            swallow = false;
            if (touch && tile.hasMenu)
                longPress.restart();
            if (touch)
                tapDelay.restart();
            else
                pressAtStart();
        }
        onPositionChanged: mouse => {
            const way = wayTo(mouse.x, mouse.y);
            if (way > Geometry.longPressSlop)
                longPress.stop();
            if (moved || way <= (touch ? Geometry.pressSlopTouch : Geometry.pressSlopMouse))
                return;
            // Dragging, or selecting, never activates.
            moved = true;
            tapDelay.stop();
            press.release(true);
        }
        onReleased: mouse => {
            if (mouse.button === Qt.RightButton)
                return;
            longPress.stop();
            if (tapDelay.running) {
                tapDelay.stop();
                pressAtStart();
            }
            const landed = !moved && !swallow && mouse.x >= 0 && mouse.x <= width && mouse.y >= 0 && mouse.y <= height;
            press.release(false);
            if (landed)
                tile.activated();
        }
        onCanceled: {
            longPress.stop();
            tapDelay.stop();
            moved = true;
            press.release(true);
        }
    }
}
