pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Notices
import Readout
import State
import Rekta
import Tray
import "services"

// The app bar on one screen (navigation.md, "App bar"): along the bottom edge, full width, and windows keep clear of
// it. The status words lead where Rekta's live state stands, the middle with what runs or the active window follows
// them, the three windows used last stand as one group against the clock, the clock stands in the centre, the
// background apps (gone while none runs), messages and controls trail, each opening the side panel on this screen on
// its facet; those whose features come later stand disabled, their reason in their tooltip. Under a full-screen window
// it slides down out of sight and comes back the same way; after login it comes that way once the splash has gone.
PanelWindow {
    id: panel

    required property ShellScreen modelData
    required property Windows windows
    required property Media media
    required property NoticeBoard notices
    required property Tray tray
    required property ControlPanel controlPanel
    // The keys' readout and the screen that shows it: the display stands in the bar of the primary screen only.
    required property KeyReadout readout
    // What deviates from normal, as the words at the start of the bar.
    required property StatusWords status
    required property ShellScreen primaryScreen
    // The toasts rise from the bar of the primary screen, above "meldungen"; it gives way to a notification's toast.
    required property Toasts toastHost
    readonly property Toaster toaster: toastHost.toaster
    required property bool startOpen
    // The Start leaves with the keyboard. KWin closes every grabbing popup as it takes the keyboard from the Start, so a
    // floating surface opened meanwhile waits for that, or it would flash and go.
    required property bool startLeavesWithKeyboard
    // The splash has gone after login (SplashEnd.arrived).
    required property bool arrived
    readonly property bool showsReadout: modelData === primaryScreen
    readonly property bool showsToasts: modelData === primaryScreen
    // The active window, when it is on this screen.
    readonly property var front: windows?.active?.isOn(modelData) ? windows.active : null
    // The windows used last here, as the bar shows them.
    readonly property var recent: windows?.recentOn(modelData, Geometry.appBarRecentRuns) ?? []
    // The open Start does not move the bar: its surface lies over it, and the bar is reached by closing the Start.
    readonly property bool away: !arrived || (windows?.fullScreenOn(modelData) ?? false)
    readonly property var middleLine: lineOfMiddle.line
    readonly property MiddleLine lineOfMiddle: MiddleLine {
        quietParts: panel.controlPanel.quiet.middleParts
        musicTitle: panel.media?.title ?? ""
        musicArtist: panel.media?.artist ?? ""
        musicPosition: panel.media?.position ?? 0
        musicLength: panel.media?.length ?? 0
        front: panel.front
        frontNamed: panel.recent.includes(panel.front)
    }
    readonly property bool floatOpen: bar.menu.open || background.menu.open || clock.calendar.open || tip.open
    readonly property bool panelOpenHere: controlPanel.shownFacet >= 0 && controlPanel.screen === modelData
    // The status words that stand, not those counted in "+N".
    readonly property var saidWords: statusWords.shown.filter(word => word.key !== "more").map(word => word.word)
    // Its floating surfaces as ShellState reads them: [{name, open, keyboard}].
    readonly property var floats: [menuPopup, backgroundPopup, calendarPopup].map(popup => ({
                name: popup.objectName,
                open: popup.surface.showing,
                keyboard: popup.hasKeyboard
            }))

    screen: modelData
    anchors.left: true
    anchors.right: true
    anchors.bottom: true
    implicitHeight: Tokens.appbarHeight
    exclusiveZone: Tokens.appbarHeight
    color: "transparent"
    // Unmapped once out of sight, so a full-screen window has the screen to itself. Mapped under the splash already: a
    // new layer surface takes some 60ms to its first frame, which the slide in would lose.
    visible: !away || bar.sliding || !arrived
    // A dock to KWin: a namespace it does not know makes a normal window, which tiling scripts move into the work area,
    // out of the zone the surface keeps clear itself. KWin reads the namespace lowercased; the fade-back knows the shell,
    // and so its popups, by this spelling.
    WlrLayershell.namespace: "docK"
    // Above the full-screen window while it slides away.
    WlrLayershell.layer: away ? WlrLayer.Overlay : WlrLayer.Top
    // A deliberate deviation: KWin blurs at the strength of its blur effect, as ext-background-effect has no radius for
    // rekta.css:913's blur(12px). The glass slides without it: a region moving out of the window leaves KWin's blur an
    // empty framebuffer.
    BackgroundEffect.blurRegion: BlurRegion {
        behind: panel.away || bar.sliding ? null : bar
    }

    // The storage word runs the banner's remedy: the free space has no place in the controls.
    signal cleanUp

    // A status word opens its place in the controls; the background word opens the menu of the background apps instead.
    // ponytail: without a background app (a capture without a tray entry) the press does nothing.
    function openWord(word: var, byPointer: bool) {
        if (word.opens === "storage")
            cleanUp();
        else if (word.opens !== "background")
            controlPanel.openAt(modelData, word.opens, byPointer);
        else if (background.present)
            background.menu.openAt(0);
    }

    // Closes every floating surface of the bar for `reason`, also one that still waits unseen for the Start.
    function closeFloats(reason: string) {
        [bar.menu, background.menu, clock.calendar].forEach(surface => surface.closeAs(reason));
    }

    AppBar {
        id: bar

        width: parent.width
        // A screen that has gone is null here until its bar goes too.
        viewportHeight: panel.modelData?.height ?? 0
        area: Qt.size(panel.modelData?.width ?? 0, panel.modelData?.height ?? 0)
        centre: clock
        centreReserve: panel.showsReadout ? display.room : 0
        away: panel.away

        AppBarStatus {
            id: statusWords

            keys: panel.status.keys
            words: panel.status.deviations
            surfaces: ({ background: background.menu })
            more: panel.status.more

            onActivated: (word, byPointer) => panel.openWord(word, byPointer)
        }

        AppBarMiddle {
            kind: panel.middleLine.kind
            parts: panel.middleLine.parts
            figuresPart: panel.middleLine.figuresPart

            onTapped: panel.controlPanel.toggle(panel.modelData, 0, true)
        }

        RunningControls {
            appBar: bar
            windows: panel.recent
            front: panel.windows?.frontOn(panel.modelData) ?? null
        }

        AppBarClock {
            id: clock

            area: bar.area
        }

        AppBarDisplay {
            id: display

            replaces: clock
            // The opposite of the display alone (ReadoutSurface), which speaks as soon as the bar starts to slide away.
            speaks: !(panel.windows?.fullScreenOn(panel.modelData) ?? false)
            word: panel.readout.word
            icon: panel.readout.icon
            level: panel.readout.level
            valueText: panel.readout.valueText
        }

        BackgroundControl {
            id: background

            apps: panel.tray.apps
            area: bar.area
            priority: 0
            opener: Component {
                QsMenuOpener {}
            }
            iconKnown: name => Quickshell.iconPath(name, true) !== ""
        }

        AppBarButton {
            id: bell

            icon: "bell"
            text: "meldungen"
            count: panel.notices.unseen
            away: panel.showsToasts && panel.toaster.countAway
            priority: 2
            expandable: true
            expanded: panel.controlPanel.shows(panel.modelData, 1)
            onClicked: panel.controlPanel.toggle(panel.modelData, 1, !bell.activeFocus)
        }

        AppBarButton {
            id: tune

            icon: "tune"
            text: "steuerung"
            priority: 1
            expandable: true
            expanded: panel.controlPanel.shows(panel.modelData, 0)
            onClicked: panel.controlPanel.toggle(panel.modelData, 0, !tune.activeFocus)
        }
    }

    Connections {
        target: panel.showsReadout ? panel.readout : null

        function onPressed() {
            display.press();
        }

        function onNews(words: string) {
            display.say(words);
        }
    }

    // A toast stands flush with the trailing edge of "meldungen", or of "mehr" while that holds it; the bar spans the
    // screen as the toasts' surface does, so its x is theirs.
    Binding {
        when: panel.showsToasts
        target: panel.toaster
        property: "trailingEdge"
        value: bell.overflowed ? bar.more.x + bar.more.width : bell.x + bell.width
    }

    // Not while "meldungen", back from "mehr", still waits unseen for the others to make room.
    Binding {
        when: panel.showsToasts
        target: panel.toaster
        property: "countInSight"
        value: !panel.away && bell.showing
    }

    // Rekta lays floating surfaces above the toasts, but KWin keeps the bar's popups below the overlay layer the toasts
    // are on, so the toasts step back to the top layer while one is open. Not while the side panel is open on this
    // screen or the Start is: on their layer a toast could lie under the panel, whose foot it covers, and KWin raises
    // the Start as it opens, before the popups it closes then have gone.
    // ponytail: with the panel open, a floating surface of the bar lies under a toast; upgrade: host the floating
    // surfaces on the overlay layer and have KWin activate them, which costs the popups' grab.
    Binding {
        when: panel.showsToasts
        target: panel.toastHost
        property: "stepsBack"
        value: panel.floatOpen && !panel.startOpen && !panel.panelOpenHere
    }

    FloatPopup {
        id: menuPopup

        objectName: "more"

        barWindow: panel
        appBar: bar
        held: panel.startLeavesWithKeyboard
        surface: bar.menu
        opener: bar.more
        place: bar.menuPlace
    }

    FloatPopup {
        id: backgroundPopup

        objectName: "background"

        barWindow: panel
        appBar: bar
        held: panel.startLeavesWithKeyboard
        surface: background.menu
        opener: background.overflowed ? bar.more : background
        place: bar.floatPlace(background.overflowed ? bar.more : background, Qt.size(background.menu.width, background.menu.height))
    }

    FloatPopup {
        id: calendarPopup

        objectName: "calendar"

        barWindow: panel
        appBar: bar
        held: panel.startLeavesWithKeyboard
        surface: clock.calendar
        opener: clock
        align: "centre"
        place: bar.floatPlace(clock, Qt.size(clock.calendar.width, clock.calendar.height), "centre")
    }

    // A tooltip rises past the bar's own window too. It never takes the pointer, so its popup lets every click through.
    PopupWindow {
        id: tipHost

        // The windows whose controls this bar's tooltip serves, as QQuickWindows (an Item's Window.window is one, never
        // the Quickshell window object), and where each popup stands in the bar's coordinates.
        readonly property var windows: [
            { window: panel.contentItem.Window.window, place: null },
            { window: menuPopup.contentItem.Window.window, place: menuPopup.origin },
            { window: backgroundPopup.contentItem.Window.window, place: backgroundPopup.origin },
            { window: calendarPopup.contentItem.Window.window, place: calendarPopup.origin }
        ]
        readonly property var source: Tips.target ? bar.tipWindow(Tips.target, windows) : null
        readonly property var place: {
            if (!tip.target)
                return { x: 0, y: 0, side: "above" };
            const size = Qt.size(tip.width, tip.height);
            return source.place ? bar.popupTipPlace(tip.target, size, source.place) : bar.tipPlace(tip.target, size);
        }

        anchor.window: panel // qmllint disable missing-property
        anchor.rect: Qt.rect(place.x, place.y, 1, 1) // qmllint disable missing-property
        implicitWidth: tip.width
        implicitHeight: tip.height
        visible: tip.open
        color: "transparent"
        mask: Region {}

        Tooltip {
            id: tip

            // Each bar's tip, from a control in the bar's window or in one of its popups, not in this popup's own.
            target: tipHost.source ? Tips.target : null
            area: bar.area
            side: tipHost.place.side
        }
    }

    // A floating surface of the bar rises past the bar's own window, so it lives in a popup of its own, placed where the
    // bar places it. The compositor closes it on a click in another program, the bar on a press in its own window. The
    // popup spans every place the surface can take beside its control and keeps that while mapped (PopupRemap says
    // why); the surface moves and changes size within it, and the rest of the popup is clear and lets every press
    // through.
    component FloatPopup: PopupWindow {
        id: host

        required property QtObject barWindow
        required property AppBar appBar
        required property FloatSurface surface
        // The bar's control that opens it: a press on it is told from one elsewhere on the bar.
        required property Item opener
        // From AppBar.floatPlace: where it goes in the bar's window, and on which side of its control.
        required property var place
        // How the surface lines up with its control, as for AppBar.floatPlace.
        property string align: "start"
        // Every place the surface can take, at its largest or its size now if that is larger, in the bar's window.
        readonly property rect reach: appBar.floatSpan(opener, Qt.size(Math.max(surface.width, Geometry.floatMinWidth, surface.maxWidth), Math.max(surface.height, surface.maxHeight)), align)
        // Where the popup stands in the bar's window, held while it is mapped.
        property rect span
        readonly property point origin: Qt.point(span.x, span.y)
        // Opened while this holds, it waits unseen.
        required property bool held
        readonly property bool hasKeyboard: surface.Window.active

        // The linter cannot see PopupAnchor's members: Quickshell and its window module depend on each other.
        anchor.window: barWindow // qmllint disable missing-property
        anchor.rect: Qt.rect(span.x, span.y, 1, 1) // qmllint disable missing-property
        implicitWidth: span.width
        implicitHeight: span.height
        mask: Region {
            item: host.surface
        }
        visible: remap.mapped
        grabFocus: true
        color: "transparent"

        function windowRect(item: Item): rect {
            const at = item.mapToItem(null, 0, 0);
            return Qt.rect(at.x, at.y, item.width, item.height);
        }

        function pressReason(at: point): string {
            return surface.pressReason(at, origin, windowRect(opener.Window.window.contentItem), windowRect(opener));
        }

        Binding on span {
            when: !remap.mapped
            value: host.reach
            restoreMode: Binding.RestoreNone
        }

        onVisibleChanged: {
            if (!visible && !remap.remapping)
                surface.popupClosed(Application.state === Qt.ApplicationActive);
        }

        PopupRemap {
            id: remap

            surface: host.surface
            room: Qt.size(host.span.width, host.span.height)
            wanted: host.surface.showing
        }

        // A finger anywhere else in the shell reaches only this popup, which closes for it.
        PressOutside {
            bounds: host.surface
            onPressedOutside: at => host.surface.dismiss(host.pressReason(at))
        }

        Component.onCompleted: {
            surface.traced = objectName;
            surface.parent = contentItem;
            surface.x = Qt.binding(() => host.place.x - host.span.x);
            surface.y = Qt.binding(() => host.place.y - host.span.y);
            surface.side = Qt.binding(() => host.place.side);
            surface.held = Qt.binding(() => host.held);
        }
    }
}
