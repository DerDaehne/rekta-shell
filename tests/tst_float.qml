pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "FloatingSurfaces"
    // Objects created inside an invisible test case are never rendered, so contact sheets would stay empty.
    visible: true
    when: windowShown
    width: 1000
    height: 600

    readonly property size window: Qt.size(1000, 600)
    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })

    Component {
        id: surfaceComponent

        FloatSurface {
            area: Qt.size(1000, 600)

            MenuItem {
                text: "open"
            }
        }
    }

    Component {
        id: rowComponent

        MenuItem {
            text: "open"
        }
    }

    Component {
        id: menuSheetComponent

        // One menu with every kind of row, a focused one among them, opened below its control; and a tip above its
        // control. On the current theme's ground.
        Rectangle {
            width: 980
            height: 560
            color: Tokens.color.bg

            IconButton {
                id: more

                objectName: "more"
                x: Tokens.spaceL
                y: Tokens.spaceL
                icon: "more"
                label: "more"
                variant: "quiet"
            }

            Menu {
                objectName: "menu"
                readonly property var at: Placement.float(parent.mapFromItem(more, 0, 0, more.width, more.height), Qt.size(width, height), Qt.size(parent.width, parent.height))

                control: more
                x: at.x
                y: at.y
                side: at.side

                MenuItem { text: "open"; keyHint: "Enter" }
                MenuItem { objectName: "focused"; text: "rename"; keyHint: "F2" }
                MenuItem { text: "print"; disabledReason: "needs a printer" }
                MenuSeparator {}
                MenuLabel { text: "sort by" }
                MenuItem { kind: "radio"; text: "name"; checked: true }
                MenuItem { kind: "radio"; text: "date" }
                MenuSeparator {}
                MenuItem { kind: "checkbox"; text: "show hidden"; checked: true }
                MenuItem { kind: "checkbox"; text: "show sizes" }
            }

            // A deeper level of the menu: icons (an image and a Rekta icon), a lead word, a time as the hint, and the
            // back row; its texts share one edge.
            Menu {
                objectName: "levelMenu"

                control: more
                x: 260
                y: 80
                open: parent.visible
                back: () => {}
                backName: "mail"

                MenuItem { lead: "Mia"; text: "Can we move the call?"; keyHint: "14:20"; icon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACgAAAAoCAMAAAC7IEhfAAAAHlBMVEX///86dvBEffF4ofW5zvrs8v7///9Be/GcuvdVifLlkWmGAAAAAXRSTlMAQObYZgAAAI1JREFUOMu11UkOgCAQRFGaocH7X9iFMaKW5DvV+sWANEUIS+wyoY8NA9lGzaCk0AxKCg3mOYwpFy85xTGszde0OoCT95ku4d7tZQ+rH1M1bCfYJIx+TlQwCZgUzAJmBYuARUFXefVFvEa8a/wf8cnws8bTw+eRTzi/M39c17dVcaekvu9HXs287NHzMQN/Vg0WT30WoAAAAABJRU5ErkJggg==" }
                MenuItem { lead: "Backups"; text: "finished"; keyHint: "14:05"; glyph: "more" }
                MenuItem { text: "remove all"; disabledReason: "nothing to remove" }
            }

            IconButton {
                id: close

                x: 600
                y: 120
                icon: "close"
                label: "close"
            }

            Tooltip {
                readonly property var at: Placement.tip(parent.mapFromItem(close, 0, 0, close.width, close.height), Qt.size(width, height), Qt.size(parent.width, parent.height))

                target: close
                text: "close"
                x: at.x
                y: at.y
                side: at.side
            }
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
    }

    function verifyInside(placed, size, label) {
        const edge = Tokens.spaceM;
        verify(placed.x >= edge && placed.x + size.width <= window.width - edge, `${label}: x ${placed.x}`);
        verify(placed.y >= edge && placed.y + size.height <= window.height - edge, `${label}: y ${placed.y}`);
    }

    function test_a_context_menu_opens_with_its_corner_at_the_point() {
        compare(Placement.at(Qt.point(100, 120), Qt.size(200, 150), window), { x: 100, y: 120, side: "below" });
    }

    function test_a_context_menu_turns_to_the_other_side_of_the_point_where_it_would_come_near_an_edge() {
        const nearCorner = Qt.point(window.width - 100, window.height - 50);
        compare(Placement.at(nearCorner, Qt.size(200, 150), window), { x: nearCorner.x - 200, y: nearCorner.y - 150, side: "above" });
        const tooBig = Placement.at(Qt.point(30, 30), Qt.size(window.width, window.height), window);
        compare(Qt.point(tooBig.x, tooBig.y), Qt.point(Tokens.spaceM, Tokens.spaceM), "kept space-m from the edge");
    }

    function test_a_surface_opens_below_its_control_at_its_leading_edge() {
        const placed = Placement.float(Qt.rect(100, 100, 80, 32), Qt.size(200, 150), window);
        compare(placed.side, "below");
        compare(placed.x, 100);
        compare(placed.y, 132 + Tokens.spaceXs);
    }

    function test_with_no_room_below_it_opens_above() {
        const placed = Placement.float(Qt.rect(100, 500, 80, 32), Qt.size(200, 150), window);
        compare(placed.side, "above");
        compare(placed.y, 500 - Tokens.spaceXs - 150);
        compare(placed.x, 100);
    }

    function test_with_room_on_neither_side_it_takes_the_larger_and_stays_inside() {
        const below = Placement.float(Qt.rect(100, 100, 80, 32), Qt.size(200, 500), window);
        compare(below.side, "below", "more room below");
        verifyInside(below, Qt.size(200, 500), "below");
        const above = Placement.float(Qt.rect(100, 400, 80, 32), Qt.size(200, 500), window);
        compare(above.side, "above", "more room above");
        verifyInside(above, Qt.size(200, 500), "above");
    }

    function test_a_surface_keeps_space_m_from_each_window_edge_its_control_touches() {
        const tall = Qt.size(200, window.height - 2 * Tokens.spaceM);
        compare(Placement.float(Qt.rect(0, 100, 80, 32), Qt.size(200, 150), window).x, Tokens.spaceM, "leading edge");
        compare(Placement.float(Qt.rect(920, 100, 80, 32), Qt.size(200, 150), window).x, window.width - Tokens.spaceM - 200, "trailing edge");
        compare(Placement.float(Qt.rect(0, 100, 80, 32), Qt.size(200, 150), window, "centre").x, Tokens.spaceM, "centred, leading edge");
        compare(Placement.float(Qt.rect(100, 0, 80, 32), tall, window).y, Tokens.spaceM, "top edge");
        const atFoot = Placement.float(Qt.rect(100, 568, 80, 32), tall, window);
        compare(atFoot.y, Tokens.spaceM, "bottom edge, too tall for either side");
    }

    function test_it_goes_below_when_it_fits_there_even_with_more_room_above() {
        compare(Placement.float(Qt.rect(100, 400, 80, 32), Qt.size(200, 100), window), { x: 100, y: 436, side: "below" });
    }

    function test_too_tall_for_either_side_with_as_much_room_on_each_it_goes_below() {
        // 264 below and 264 above.
        compare(Placement.float(Qt.rect(100, 284, 80, 32), Qt.size(200, 300), window), { x: 100, y: 284, side: "below" });
    }

    function test_it_goes_below_only_when_it_fits_there_with_space_m_to_spare() {
        // 228 below and 300 above, counted from space-m: 232 fits only above.
        compare(Placement.float(Qt.rect(100, 320, 80, 32), Qt.size(200, 232), window), { x: 100, y: 320 - Tokens.spaceXs - 232, side: "above" });
    }

    function test_too_tall_for_either_side_it_takes_the_side_with_more_room_inside_the_window_over_its_control() {
        const size = Qt.size(200, window.height - 2 * Tokens.spaceM);
        compare(Placement.float(Qt.rect(100, 100, 80, 32), size, window), { x: 100, y: Tokens.spaceM, side: "below" }, "more room below; it covers the control");
        compare(Placement.float(Qt.rect(100, 450, 80, 32), size, window), { x: 100, y: Tokens.spaceM, side: "above" }, "more room above");
        const shorter = Qt.size(200, 500);
        compare(Placement.float(Qt.rect(100, 100, 80, 32), shorter, window).y, window.height - Tokens.spaceM - 500, "pushed up to space-m from the bottom");
    }

    function test_a_centred_surface_is_as_far_left_of_the_control_s_centre_as_right_of_it() {
        const placed = Placement.float(Qt.rect(500, 100, 80, 32), Qt.size(250, 150), window, "centre");
        compare(placed.x + 125, 540);
    }

    function test_a_centred_surface_never_leaves_the_window() {
        const size = Qt.size(250, 300);
        for (let x = -40; x <= 1040; x += 60) {
            for (let y = -20; y <= 620; y += 40)
                verifyInside(Placement.float(Qt.rect(x, y, 48, 32), size, window, "centre"), size, `control at ${x}, ${y}`);
        }
    }

    function test_near_the_trailing_edge_it_opens_from_the_control_s_trailing_edge() {
        const placed = Placement.float(Qt.rect(900, 100, 80, 32), Qt.size(200, 150), window);
        compare(placed.x, 980 - 200);
        const offRight = Placement.float(Qt.rect(950, 100, 80, 32), Qt.size(200, 150), window);
        compare(offRight.x, window.width - Tokens.spaceM - 200, "a control past the edge opens from the window's edge");
    }

    function test_a_surface_never_leaves_the_window() {
        const size = Qt.size(250, 300);
        for (let x = -40; x <= 1040; x += 60) {
            for (let y = -20; y <= 620; y += 40)
                verifyInside(Placement.float(Qt.rect(x, y, 48, 32), size, window), size, `control at ${x}, ${y}`);
        }
    }

    function test_a_tip_sits_centred_above_its_control() {
        const placed = Placement.tip(Qt.rect(400, 300, 32, 32), Qt.size(60, 25), window);
        compare(placed.side, "above");
        compare(placed.x, 416 - 30);
        compare(placed.y, 300 - Tokens.tipGap - 25);
    }

    function test_a_tip_goes_below_when_there_is_no_room_above() {
        const placed = Placement.tip(Qt.rect(400, 20, 32, 32), Qt.size(60, 25), window);
        compare(placed.side, "below");
        compare(placed.y, 52 + Tokens.tipGap);
    }

    function test_a_tip_keeps_off_the_window_s_sides() {
        compare(Placement.tip(Qt.rect(0, 300, 32, 32), Qt.size(120, 25), window).x, Tokens.spaceM);
        compare(Placement.tip(Qt.rect(980, 300, 20, 32), Qt.size(120, 25), window).x, window.width - Tokens.spaceM - 120);
    }

    function test_a_surface_has_the_ground_a_hairline_edge_and_no_shadow() {
        Prefs.theme = "dark";
        const surface = createTemporaryObject(surfaceComponent, testCase);
        compare(surface.color, Tokens.color.bg);
        compare(surface.border.color, Tokens.color.textContrastMedium);
        compare(surface.border.width, 1);
        compare(findChild(surface, "frame").radius, 0);
        surface.open = true;
        const row = surface.rows[0];
        // A Column lays out at polish.
        tryCompare(surface, "height", 2 + 2 * Tokens.spaceXs + Tokens.controlHeight, 1000, "space-xs above the first row and below the last");
        compare(row.mapToItem(surface, 0, 0).y, 1 + Tokens.spaceXs);
        compare(surface.z, Tokens.layerFloat);
    }

    // Only rows that show count, so the width is measured open.
    function test_a_surface_is_as_wide_as_its_widest_row_between_12rem_and_24rem() {
        const surface = createTemporaryObject(surfaceComponent, testCase, { open: true });
        compare(surface.width, 192, "a short row still gets 12rem");
        const row = createTemporaryObject(rowComponent, surface.rows[0].parent, { text: "rename this schedule and every run in it", keyHint: "Ctrl Shift R" });
        compare(surface.width, Math.min(384, row.implicitWidth + 2));
        verify(row.implicitWidth > 192, "the long row widens it");
        row.text = "rename this schedule, every run in it, every note and every file the runs have written, at once";
        compare(surface.width, 384, "at most 24rem");
        surface.area = Qt.size(300, 600);
        compare(surface.width, 300 - 2 * Tokens.spaceM, "less in a narrow window, space-m from its sides");
        surface.area = Qt.size(180, 600);
        compare(surface.width, 192, "the minimum wins, as min-width does");
    }

    function test_a_surface_is_at_most_24rem_or_60_percent_high_and_scrolls_the_rest() {
        const surface = createTemporaryObject(surfaceComponent, testCase, { open: true });
        const column = surface.rows[0].parent;
        for (let i = 0; i < 20; i++)
            createTemporaryObject(rowComponent, column, { text: `run ${i}` });
        surface.area = Qt.size(1000, 800);
        tryCompare(surface, "height", 384);
        surface.area = Qt.size(1000, 600);
        compare(surface.height, 360, "or 60% of the window");
        const scroller = findChild(surface, "scroller");
        verify(scroller.contentHeight > scroller.height);
        verify(scroller.interactive, "it scrolls");
        surface.area = Qt.size(1000, 400);
        compare(surface.height, 240);
        surface.area = Qt.size(1000, 60);
        compare(surface.height, 60 - 2 * Tokens.spaceM, "in a low window, at most the window less space-m on each side");
        verify(scroller.interactive, "it scrolls the rest");
    }

    // Where the picture of the opening surface lies in it, top and height.
    function free(surface: FloatSurface): var {
        const opening = findChild(surface, "opening");
        return [opening.y, opening.height];
    }

    function test_a_surface_opens_with_a_fade_over_duration_short_on_ease_landing() {
        Prefs.motion = "on";
        const surface = createTemporaryObject(surfaceComponent, testCase);
        for (const time of ["first", "again"]) {
            surface.open = true;
            compare(surface.opacity, 0, `${time}: it fades in`);
            findChild(surface, "comingIn").stop();
            surface.entry = 0;
            const stray = Glide.strayOnWay(testCase, surface, "opacity", () => findChild(surface, "comingIn").start(), 1, Tokens.durationShort, landing);
            verify(stray < 0.03, `${time}: strays ${stray}`);
            surface.open = false;
        }
    }

    function test_the_edge_at_its_control_stands_still_while_the_last_eighth_away_from_it_comes_free() {
        const surface = createTemporaryObject(surfaceComponent, testCase, { open: true });
        const height = surface.height;
        compare(Tokens.floatReveal, 0.125, "premise");
        surface.entry = 0;
        compare(free(surface), [0, 0.875 * height], "below its control the top stands");
        surface.entry = 0.6;
        fuzzyCompare(free(surface)[1], 0.95 * height, 1e-6);
        surface.side = "above";
        fuzzyCompare(free(surface)[0], 0.05 * height, 1e-6, "above it the bottom stands");
        fuzzyCompare(free(surface)[0] + free(surface)[1], height, 1e-6);
        surface.entry = 1;
        verify(!findChild(surface, "opening").visible, "open, the surface draws itself");
        compare([surface.y, surface.height], [0, height], "it never moved");
    }

    function test_a_surface_its_host_holds_stays_open_unseen_and_comes_in_once_let_go() {
        Prefs.motion = "on";
        const surface = createTemporaryObject(surfaceComponent, testCase, { held: true });
        const seen = closeReasonsOf(surface);
        const comingIn = findChild(surface, "comingIn");
        surface.open = true;
        verify(!surface.visible, "unseen while held");
        verify(!comingIn.running);
        surface.held = false;
        verify(surface.visible);
        verify(comingIn.running, "it comes in from the moment it shows");
        compare(surface.opacity, 0);
        tryVerify(() => !comingIn.running, Tokens.durationShort * 4);
        verify(surface.open);
        compare(seen.length, 0, "waiting wrote no close");
    }

    function test_a_surface_leaves_at_once() {
        Prefs.motion = "on";
        const surface = createTemporaryObject(surfaceComponent, testCase, { open: true });
        tryCompare(surface, "entry", 1, Tokens.durationShort * 4);
        surface.open = false;
        verify(!surface.visible);
        wait(Tokens.durationShort / 3);
        verify(!surface.visible, "and stays gone, with nothing played out");
    }

    function test_under_reduced_motion_a_surface_is_there_at_once() {
        Prefs.motion = "off";
        const surface = createTemporaryObject(surfaceComponent, testCase);
        surface.open = true;
        verify(surface.visible);
        compare(surface.opacity, 1);
        compare(surface.hidden, 0);
        verify(!findChild(surface, "opening").visible);
    }

    // The menu and the tip follow the one current theme and density, so the sheet is drawn once per pair.
    function test_contact_sheet_of_a_menu_and_a_tip_in_both_themes_and_densities() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Prefs.motion = "off";
        for (const theme of ["light", "dark"]) {
            for (const density of ["compact", "comfortable"]) {
                Prefs.theme = theme;
                Prefs.density = density;
                const sheet = createTemporaryObject(menuSheetComponent, testCase);
                const menu = findChild(sheet, "menu");
                menu.open = true;
                findChild(sheet, "focused").forceActiveFocus();
                waitForRendering(sheet);
                grabImage(sheet).save(`float-sheet-${theme}-${density}.png`);
                compare(menu.side, "below", `${theme} ${density}`);
                sheet.destroy();
            }
        }
    }

    // Runs after every call queued before it.
    Component {
        id: laterComponent

        QtObject {
            property bool ran: false

            Component.onCompleted: Qt.callLater(() => ran = true)
        }
    }

    function closeReasonsOf(surface: FloatSurface): var {
        const seen = [];
        surface.closedFor.connect((reason, sinceOpen) => seen.push({ reason, sinceOpen }));
        return seen;
    }

    function test_a_surface_names_who_closed_it_once_per_close() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        const seen = closeReasonsOf(surface);
        const closers = {
            "press-outside": () => surface.dismiss("press-outside"),
            "press-on-bar": () => surface.dismiss("press-on-bar"),
            "popup-done": () => surface.popupClosed(true),
            "keyboard-lost": () => surface.popupClosed(false)
        };
        for (const reason of Object.keys(closers)) {
            surface.open = true;
            closers[reason]();
            tryVerify(() => !surface.open, 1000, reason);
        }
        compare(seen.map(close => close.reason).join(), "press-outside,press-on-bar,popup-done,keyboard-lost");
    }

    function test_a_surface_closed_by_code_says_other_and_forgets_the_reason_for_the_next_close() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        const seen = closeReasonsOf(surface);
        surface.open = true;
        surface.closeReason = "escape";
        surface.open = false;
        surface.open = true;
        surface.open = false;
        compare(seen.map(close => close.reason).join(), "escape,other");
    }

    function test_the_first_closer_in_a_turn_gives_the_reason_and_the_later_ones_add_no_line() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        const seen = closeReasonsOf(surface);
        surface.open = true;
        surface.dismiss("press-outside");
        surface.popupClosed(true);
        surface.dismiss("press-on-bar");
        tryVerify(() => !surface.open);
        const later = createTemporaryObject(laterComponent, testCase);
        tryVerify(() => later.ran);
        surface.open = true;
        surface.open = false;
        compare(seen.map(close => close.reason).join(), "press-outside,other");
    }

    function test_a_dismiss_of_a_surface_that_is_already_closed_writes_nothing() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        const seen = closeReasonsOf(surface);
        surface.dismiss("press-outside");
        surface.popupClosed(false);
        const later = createTemporaryObject(laterComponent, testCase);
        tryVerify(() => later.ran);
        compare(seen.length, 0);
        surface.open = true;
        surface.open = false;
        compare(seen.map(close => close.reason).join(), "other");
    }

    function test_a_surface_reports_the_time_since_it_opened() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        const seen = closeReasonsOf(surface);
        surface.open = true;
        wait(120);
        surface.open = false;
        compare(seen.length, 1);
        verify(seen[0].sinceOpen >= 100 && seen[0].sinceOpen < 1000, seen[0].sinceOpen + " ms");
    }

    function test_the_journal_line_names_the_surface_the_reason_and_the_time() {
        const surface = createTemporaryObject(surfaceComponent, testCase, { traced: "background" });
        compare(surface.closeLine("escape", 1970), "rekta-float: surface=background reason=escape ms=1970");
    }

    function test_a_surface_without_a_name_writes_no_journal_line() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        compare(surface.closeLine("escape", 5), "");
    }

    function test_a_press_the_popup_was_handed_is_told_by_where_it_lands_on_the_host_window() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        const bar = Qt.rect(0, 500, 1000, 40);
        const opener = Qt.rect(800, 500, 100, 40);
        const origin = Qt.point(700, 100);
        compare(surface.pressReason(Qt.point(150, 420), origin, bar, opener), "second-press", "on the opener");
        compare(surface.pressReason(Qt.point(-600, 420), origin, bar, opener), "press-on-bar", "on the bar, not the opener");
        compare(surface.pressReason(Qt.point(10, 10), origin, bar, opener), "press-outside", "above the bar");
        compare(surface.pressReason(Qt.point(300, 420), origin, bar, opener), "press-outside", "past the bar's trailing edge");
    }

    function test_a_late_second_press_leaves_no_reason_for_the_next_close() {
        const surface = createTemporaryObject(surfaceComponent, testCase);
        const seen = closeReasonsOf(surface);
        surface.open = true;
        surface.dismiss("press-outside");
        tryVerify(() => !surface.open);
        surface.closeAs("second-press");
        surface.open = true;
        surface.open = false;
        compare(seen.map(close => close.reason).join(), "press-outside,other");
    }
}
