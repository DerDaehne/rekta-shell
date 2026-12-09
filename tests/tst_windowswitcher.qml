pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami

// The layout KWin loads as its window switcher, wired to stand-ins for KWin's and Kirigami's types.
TestCase {
    id: testCase

    name: "WindowSwitcher"

    property var activated: []

    readonly property Component layout: Qt.createComponent(Qt.resolvedUrl("../kwin/tabbox/rekta-recent/contents/ui/main.qml"))

    // KWin's model of the windows in focus order, which chooses by activate().
    ListModel {
        id: windows

        function activate(index: int) {
            testCase.activated = [...testCase.activated, index];
        }

        ListElement {
            caption: "notes.txt — Kate"
            icon: "kate"
            windowId: "{00000000-0000-0000-0000-00000000000a}"
        }
        ListElement {
            caption: "~ : zsh — Konsole"
            icon: "konsole"
            windowId: "{00000000-0000-0000-0000-00000000000b}"
        }
        ListElement {
            caption: "Downloads — Dolphin"
            icon: "dolphin"
            windowId: "{00000000-0000-0000-0000-00000000000c}"
        }
    }

    ListModel {
        id: noWindows
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        activated = [];
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.transparency = "system";
        KWin.Workspace.activeWindow = null;
        // qmllint disable read-only-property
        Kirigami.Units.longDuration = 200;
    }

    function make(): var {
        return createTemporaryObject(layout, testCase, {
            model: windows
        });
    }

    function stackOf(switcher: var): var {
        return findChild(switcher.item.contentItem, "stack");
    }

    function test_the_layout_loads() {
        compare(layout.status, Component.Ready, layout.errorString());
        verify(make() !== null);
    }

    function test_the_window_covers_the_screen_it_opens_on_and_shows_only_while_windows_run() {
        const switcher = make();
        switcher.screenGeometry = Qt.rect(100, 50, 800, 600);
        compare([switcher.item.x, switcher.item.y, switcher.item.width, switcher.item.height], [100, 50, 800, 600]);
        compare(switcher.item.visible, false);
        switcher.visible = true;
        tryCompare(switcher.item, "visible", true);
        switcher.model = noWindows;
        tryCompare(switcher.item, "visible", false);
    }

    function test_kwin_blurs_what_lies_behind_unless_transparency_is_reduced() {
        const switcher = make();
        compare(switcher.item.kwin_blur, true);
        Prefs.transparency = "reduce";
        compare(switcher.item.kwin_blur, undefined);
    }

    function test_the_whole_surface_fades_in_by_the_square_root_of_the_entry_so_the_blur_follows_the_shading() {
        const switcher = make();
        const stack = stackOf(switcher);
        stack.entry = 0.25;
        compare(stack.opacity, 0.5);
        compare(switcher.item.opacity, 0.5);
    }

    function test_the_stack_comes_in_as_kwin_shows_it() {
        Prefs.motion = "on";
        const switcher = make();
        const comingIn = findChild(stackOf(switcher), "comingIn");
        verify(!comingIn.running);
        switcher.aboutToShow();
        verify(comingIn.running);
    }

    function test_kwin_s_instant_animation_speed_reaches_rekta_as_reduced_motion() {
        const switcher = make();
        compare(Prefs.systemReducedMotion, false);
        // qmllint disable read-only-property
        Kirigami.Units.longDuration = 1;
        compare(Prefs.systemReducedMotion, true);
        // qmllint disable read-only-property
        Kirigami.Units.longDuration = 200;
        compare(Prefs.systemReducedMotion, false);
    }

    function test_choosing_a_tile_asks_kwin_to_activate_its_window() {
        stackOf(make()).chosen(2);
        compare(activated, [2]);
    }

    function test_a_click_on_the_shading_chooses_the_window_that_has_the_keyboard_and_without_one_nothing() {
        const stack = stackOf(make());
        KWin.Workspace.activeWindow = {
            internalId: "{00000000-0000-0000-0000-00000000000b}"
        };
        stack.dismissed();
        compare(activated, [1]);
        KWin.Workspace.activeWindow = null;
        stack.dismissed();
        compare(activated, [1]);
    }

    function test_kwin_s_focus_and_the_stack_s_follow_each_other() {
        const switcher = make();
        const stack = stackOf(switcher);
        switcher.currentIndex = 2;
        compare(stack.currentIndex, 2);
        stack.currentIndex = 1;
        compare(switcher.currentIndex, 1);
    }

    function test_the_tiles_show_the_windows_kwin_names_with_their_pictures_and_icons() {
        const stack = stackOf(make());
        const tile = findChild(stack, "tiles").children.filter(item => item instanceof PreviewTile)[0];
        compare(tile.title, "notes.txt — Kate");
        compare(findChild(tile, "icon").item.objectName, "kirigamiIcon", "drawn by Kirigami's icon");
        compare(findChild(tile, "icon").item.source, "kate");
        compare(findChild(tile, "preview").item.wId, "{00000000-0000-0000-0000-00000000000a}");
    }
}
