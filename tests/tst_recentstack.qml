pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets

TestCase {
    id: testCase

    name: "RecentStack"
    visible: true
    when: windowShown
    width: 1920
    height: 1080

    property RecentStack stack
    property var chosen: []
    property int dismissals: 0

    // KWin's window switcher as the stack sees it: the windows in focus order, the active one first.
    ListModel {
        id: windows

        ListElement {
            caption: "notes.txt — Kate"
            icon: ""
            windowId: "{00000000-0000-0000-0000-00000000000a}"
        }
        ListElement {
            caption: "~ : zsh — Konsole"
            icon: ""
            windowId: "{00000000-0000-0000-0000-00000000000b}"
        }
        ListElement {
            caption: "Downloads — Dolphin"
            icon: ""
            windowId: "{00000000-0000-0000-0000-00000000000c}"
        }
        ListElement {
            caption: "Quarterly report.odt — LibreOffice Writer"
            icon: ""
            windowId: "{00000000-0000-0000-0000-00000000000d}"
        }
    }

    // A window's picture, wider than its top: the tile crops it to fill.
    Component {
        id: pictureComponent

        Rectangle {
            property var window
            readonly property size pictureSize: Qt.size(1600, 900)

            color: ["#8aa0b4", "#b4a08a", "#8ab49a", "#a48ab4"][parseInt(String(window).slice(-2, -1), 16) % 4]
        }
    }

    Component {
        id: stackComponent

        RecentStack {
            width: testCase.width
            height: testCase.height
            model: windows
            preview: pictureComponent
            onChosen: index => testCase.chosen = [...testCase.chosen, index]
            onDismissed: testCase.dismissals++
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        chosen = [];
        dismissals = 0;
        stack = createTemporaryObject(stackComponent, testCase, {
            currentIndex: 1
        });
        stack.appear();
        waitForRendering(stack);
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.contrast = "system";
    }

    function tileAt(index: int): PreviewTile {
        return findChild(stack, "tiles").children.filter(item => item instanceof PreviewTile)[index] ?? null;
    }

    function tiles(): var {
        return [0, 1, 2, 3].map(tileAt);
    }

    function test_the_windows_stand_as_preview_tiles_four_units_wide_and_two_high_in_their_order() {
        compare(tiles().map(tile => tile.title), ["notes.txt — Kate", "~ : zsh — Konsole", "Downloads — Dolphin", "Quarterly report.odt — LibreOffice Writer"]);
        for (const tile of tiles()) {
            compare(tile.width, 4 * Tokens.tileUnit + 3 * Tokens.spaceS);
            compare(tile.height, 2 * Tokens.tileUnit);
        }
        compare(tileAt(1).x - tileAt(0).x, tileAt(0).width + Tokens.spaceS, "space-s between tiles");
        verify(findChild(tileAt(0), "preview").item !== null, "each tile shows its window's picture");
    }

    function test_the_row_stands_in_the_middle_while_it_fits_and_from_its_leading_edge_once_it_does_not() {
        const row = findChild(stack, "row");
        const rowWidth = 4 * stack.tileWidth + 3 * Tokens.spaceS + 2 * Tokens.spaceXl;
        stack.width = rowWidth + 400;
        compare(row.leftMargin, 200);
        stack.width = rowWidth - 1;
        compare(row.leftMargin, 0);
        compare(row.y, (stack.height - row.height) / 2, "in the middle of the screen, top to bottom");
    }

    function test_the_window_the_host_put_the_focus_on_has_it_as_the_stack_comes_in() {
        verify(tileAt(1).activeFocus);
        verify(!tileAt(0).activeFocus);
    }

    function test_the_arrows_move_the_focus_and_stay_at_the_ends() {
        keyClick(Qt.Key_Right);
        compare(stack.currentIndex, 2);
        verify(tileAt(2).activeFocus);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Right);
        compare(stack.currentIndex, 3, "the last tile keeps the focus");
        for (let step = 0; step < 5; step++)
            keyClick(Qt.Key_Left);
        compare(stack.currentIndex, 0, "the first tile keeps the focus");
        verify(tileAt(0).activeFocus);
        compare(chosen, [], "moving chooses nothing");
    }

    function test_a_focus_the_host_moves_follows_on_the_tiles() {
        stack.currentIndex = 3;
        verify(tileAt(3).activeFocus);
        stack.currentIndex = 0;
        verify(tileAt(0).activeFocus);
    }

    function test_the_focused_tile_scrolls_into_view_with_space_xl_clear() {
        stack.width = 2 * stack.tileWidth;
        const row = findChild(stack, "row");
        stack.currentIndex = 3;
        const right = tileAt(3).mapToItem(row, 0, 0).x + tileAt(3).width;
        compare(right, row.width - Tokens.spaceXl, "its trailing edge space-xl from the view's");
        stack.currentIndex = 0;
        compare(tileAt(0).mapToItem(row, 0, 0).x, Tokens.spaceXl);
    }

    function test_it_comes_in_from_the_start_of_the_row_whatever_the_last_use_left() {
        stack.width = 3 * stack.tileWidth;
        const row = findChild(stack, "row");
        stack.currentIndex = 3;
        verify(row.contentX > 0, "scrolled to the last tile");
        stack.currentIndex = 1;
        stack.appear();
        compare(row.contentX, 0);
        verify(tileAt(0).mapToItem(row, 0, 0).x >= 0, "the first tile is in view");
        stack.width = 6 * stack.tileWidth;
        stack.appear();
        verify(row.leftMargin > 0, "a row that fits stands in the middle");
        compare(row.contentX, -row.leftMargin);
        compare(tileAt(0).mapToItem(stack, 0, 0).x, row.leftMargin + Tokens.spaceXl, "and shows its first tile there");
    }

    function test_home_and_end_go_to_the_ends() {
        keyClick(Qt.Key_End);
        compare(stack.currentIndex, 3);
        verify(tileAt(3).activeFocus);
        keyClick(Qt.Key_Home);
        compare(stack.currentIndex, 0);
        verify(tileAt(0).activeFocus);
        compare(chosen, []);
    }

    function test_the_tiles_stand_space_s_below_the_top_of_the_row() {
        const row = findChild(stack, "row");
        compare(tileAt(0).y, Tokens.spaceS);
        compare(row.height, stack.tileHeight + 2 * Tokens.spaceS);
    }

    function test_enter_chooses_the_focused_window() {
        keyClick(Qt.Key_Return);
        compare(chosen, [1]);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Enter);
        compare(chosen, [1, 2]);
        compare(dismissals, 0);
    }

    function test_a_click_on_a_tile_chooses_its_window_and_closes_nothing_else() {
        mouseClick(tileAt(2));
        compare(chosen, [2]);
        compare(dismissals, 0);
    }

    function test_a_click_on_the_shading_closes_it_and_one_between_the_tiles_does_nothing() {
        mouseClick(stack, 20, 20);
        compare(dismissals, 1, "on the shading");
        const gap = tileAt(0).mapToItem(stack, tileAt(0).width + Tokens.spaceS / 2, tileAt(0).height / 2);
        mouseClick(stack, gap.x, gap.y);
        const padding = tileAt(0).mapToItem(stack, tileAt(0).width / 2, -Tokens.spaceS / 2);
        mouseClick(stack, padding.x, padding.y);
        compare(dismissals, 1, "between two tiles and in the row's padding");
        compare(chosen, []);
    }

    // An icon KWin hands over is drawn by the host's own picture, given the icon as its source.
    Component {
        id: iconComponent

        Item {
            property var source
        }
    }

    function test_the_host_draws_each_window_s_icon_from_what_the_model_gives() {
        windows.setProperty(2, "icon", "dolphin-icon");
        stack.iconPicture = iconComponent;
        const icon = findChild(tileAt(2), "icon").item;
        compare(icon.source, "dolphin-icon");
        compare([icon.width, icon.height], [Geometry.iconSize, Geometry.iconSize]);
        windows.setProperty(2, "icon", "");
    }

    function test_a_window_s_tile_is_found_by_its_id() {
        compare(stack.indexOf("{00000000-0000-0000-0000-00000000000c}"), 2);
        compare(stack.indexOf("{00000000-0000-0000-0000-0000000000ff}"), -1);
    }

    function test_it_and_its_shading_fade_in_over_duration_short_on_ease_in() {
        Prefs.motion = "on";
        const comingIn = findChild(stack, "comingIn");
        stack.appear();
        verify(comingIn.running);
        compare(comingIn.duration, Tokens.durationShort);
        compare(comingIn.easing.type, Easing.Bezier);
        compare(comingIn.easing.bezierCurve, Tokens.easeIn);
        verify(stack.opacity < 1);
        tryVerify(() => stack.entry === 1, 1000);
        compare(stack.opacity, 1);
    }

    function test_under_reduced_motion_it_stands_at_once() {
        stack.appear();
        tryVerify(() => stack.entry === 1, 50);
        compare(stack.opacity, 1);
    }

    function test_with_kwin_s_blur_shading_tiles_and_blur_show_by_entry_together() {
        stack.surfaceFades = true;
        stack.entry = 0.36;
        compare(stack.surfaceOpacity, 0.6);
        compare(stack.opacity * stack.surfaceOpacity, 0.36, "what it draws, through its window's opacity");
        compare(stack.surfaceOpacity * stack.surfaceOpacity, 0.36, "KWin's blur, which goes with the square");
    }

    function test_the_shading_is_the_sheet_s_and_follows_the_look() {
        const shading = findChild(stack, "shading");
        compare(shading.color, Tokens.color.shading);
        Prefs.theme = "dark";
        compare(shading.color, Tokens.dark.shading);
    }

    // Windows behind the shading: light and dark halves, so the sheet shows the shading over both.
    Component {
        id: deskComponent

        Rectangle {
            width: testCase.width
            height: testCase.height
            color: "white"

            Rectangle {
                x: parent.width / 2
                width: parent.width / 2
                height: parent.height
                color: "black"
            }
        }
    }

    function test_contact_sheet_of_the_stack_in_each_colour_set() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        const desk = createTemporaryObject(deskComponent, testCase);
        stack.parent = desk;
        for (const set of ContactSheets.colourSets) {
            Prefs.theme = set === "light" ? "light" : "dark";
            Prefs.ground = set.startsWith("black") ? "black" : "normal";
            Prefs.contrast = set === "black-contrast" ? "more" : "system";
            stack.currentIndex = 1;
            waitForRendering(desk);
            grabImage(desk).save(`recentstack-${set}.png`);
        }
        Prefs.ground = "normal";
    }
}
