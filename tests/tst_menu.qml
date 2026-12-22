pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "Ink.js" as Ink

TestCase {
    id: testCase

    name: "Menu"
    visible: true
    when: windowShown
    width: 1000
    height: 600

    Component {
        id: sceneComponent

        Item {
            width: 1000
            height: 600

            Button {
                id: viewButton

                objectName: "control"
                x: 40
                y: 40
                text: "view"
            }

            Button {
                objectName: "after"
                x: 200
                y: 40
                text: "after"
            }

            Menu {
                objectName: "menu"
                control: viewButton
                x: 40
                y: 80

                MenuItem { objectName: "open"; text: "open"; keyHint: "Enter" }
                MenuItem { objectName: "rename"; text: "rename"; keyHint: "F2" }
                MenuItem { objectName: "archive"; text: "archive"; visible: false }
                MenuItem { objectName: "print"; text: "print"; disabledReason: "needs a printer" }
                MenuSeparator { objectName: "separator" }
                MenuLabel { objectName: "groupLabel"; text: "sort by" }
                MenuItem { objectName: "name"; kind: "radio"; text: "name"; checked: true }
                MenuItem { objectName: "date"; kind: "radio"; text: "date" }
                MenuItem { objectName: "duration"; kind: "radio"; text: "duration" }
                MenuSeparator {}
                MenuItem { objectName: "hidden"; kind: "checkbox"; text: "show hidden" }
            }
        }
    }

    Component {
        id: longMenuComponent

        Menu {
            area: Qt.size(1000, 300)

            Repeater {
                model: 30

                delegate: MenuItem {
                    required property int index

                    objectName: `run ${index}`
                    text: `run ${index}`
                }
            }
        }
    }

    Component {
        id: spy

        SignalSpy {
            signalName: "chosen"
        }
    }

    property Item scene
    property Menu menu
    property SignalSpy chosen

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        scene = createTemporaryObject(sceneComponent, testCase);
        menu = findChild(scene, "menu");
        chosen = createTemporaryObject(spy, testCase, { target: menu });
    }

    function cleanup() {
        Prefs.theme = "system";
        Prefs.density = "auto";
    }

    function row(name) {
        return findChild(scene, name);
    }

    // Opened from the keyboard: the control has the focus, as a click gives none.
    function openFromKeys(index) {
        row("control").forceActiveFocus();
        menu.openAt(index);
    }

    function test_arrows_move_through_the_items_and_wrap_around_both_ends() {
        openFromKeys(0);
        verify(row("open").activeFocus);
        keyClick(Qt.Key_Down);
        verify(row("rename").activeFocus);
        keyClick(Qt.Key_Down);
        verify(row("print").activeFocus, "a disabled item stays in the list");
        keyClick(Qt.Key_Down);
        verify(row("name").activeFocus, "separators and group labels are passed over");
        keyClick(Qt.Key_Up);
        verify(row("print").activeFocus);
        keyClick(Qt.Key_End);
        verify(row("hidden").activeFocus);
        keyClick(Qt.Key_Down);
        verify(row("open").activeFocus, "down from the last wraps to the first");
        keyClick(Qt.Key_Up);
        verify(row("hidden").activeFocus, "up from the first wraps to the last");
        keyClick(Qt.Key_Home);
        verify(row("open").activeFocus);
        verify(menu.open);
    }

    function test_a_letter_jumps_to_the_next_item_starting_with_it() {
        openFromKeys(0);
        keyClick(Qt.Key_R);
        verify(row("rename").activeFocus);
        keyClick(Qt.Key_D);
        verify(row("date").activeFocus);
        keyClick(Qt.Key_D);
        verify(row("duration").activeFocus, "the next one with that letter");
        keyClick(Qt.Key_D);
        verify(row("date").activeFocus, "and around");
        keyClick(Qt.Key_N);
        verify(row("name").activeFocus, "after the focused item and around");
        keyClick(Qt.Key_S);
        verify(row("hidden").activeFocus, "the label counts, not the kind");
        keyClick(Qt.Key_X);
        verify(row("hidden").activeFocus, "no match keeps the focus");
        keyClick(Qt.Key_R, Qt.ControlModifier);
        verify(row("hidden").activeFocus, "a letter with Ctrl is a shortcut, not a jump");
    }

    function test_escape_closes_and_gives_the_focus_back_to_the_control() {
        openFromKeys(2);
        verify(row("print").activeFocus);
        keyClick(Qt.Key_Escape);
        verify(!menu.open);
        verify(!menu.visible);
        verify(row("control").activeFocus);
        compare(chosen.count, 0);
    }

    function test_tab_closes_and_moves_on_from_the_control() {
        openFromKeys(1);
        keyClick(Qt.Key_Tab);
        verify(!menu.open);
        verify(row("after").activeFocus, "on to what follows the control");
        openFromKeys(1);
        keyClick(Qt.Key_Backtab);
        verify(!menu.open);
        verify(row("control").activeFocus, "Shift+Tab goes back to the control");
    }

    function test_enter_and_space_choose_the_focused_item_and_return_the_focus() {
        openFromKeys(1);
        keyClick(Qt.Key_Return);
        verify(!menu.open);
        compare(chosen.count, 1);
        compare(chosen.signalArguments[0][0], row("rename"));
        verify(row("control").activeFocus);
        openFromKeys(0);
        keyClick(Qt.Key_Space);
        compare(chosen.count, 2);
        compare(chosen.signalArguments[1][0], row("open"));
        verify(!menu.open);
    }

    function test_opened_from_the_keyboard_the_first_row_shows_the_focus() {
        openFromKeys(0);
        verify(row("open").activeFocus);
        verify(findChild(row("open"), "tint").visible);
    }

    function test_opened_by_a_click_no_row_shows_focus_until_a_key_moves_to_one() {
        menu.openAt(0);
        verify(menu.open);
        verify(menu.activeFocus, "the menu holds the keys");
        compare(menu.focusedIndex(), -1);
        verify(!findChild(row("open"), "tint").visible);
        keyClick(Qt.Key_Up);
        verify(row("hidden").activeFocus, "up from no row goes to the last");
        keyClick(Qt.Key_Home);
        verify(findChild(row("open"), "tint").visible);
    }

    function test_a_click_on_an_item_chooses_it_without_moving_the_focus() {
        menu.openAt(0);
        // The rows' column lays out at polish.
        waitForRendering(menu);
        mouseClick(row("rename"));
        compare(chosen.count, 1);
        compare(chosen.signalArguments[0][0], row("rename"));
        verify(!menu.open);
        verify(!row("control").activeFocus, "the control never had the focus");
        menu.openAt(0);
        mouseClick(row("groupLabel"));
        mouseClick(row("separator"));
        verify(menu.open, "a group label or a hairline is no choice");
        compare(chosen.count, 1);
    }

    function test_a_press_on_the_part_still_hidden_as_the_menu_opens_meets_the_item_that_will_stand_there() {
        openFromKeys(0);
        const surface = findChild(menu, "comingIn").target;
        findChild(menu, "comingIn").stop();
        surface.entry = 0;
        const last = row("hidden");
        verify(last.mapToItem(surface, 0, last.height / 2).y > surface.height - surface.hidden, "premise: its middle is hidden");
        mouseClick(last);
        compare(chosen.count, 1);
        verify(last.checked);
    }

    function test_a_checkbox_item_toggles_and_leaves_the_menu_open() {
        openFromKeys(-1);
        const hidden = row("hidden");
        verify(hidden.activeFocus);
        verify(!hidden.checked);
        keyClick(Qt.Key_Return);
        verify(hidden.checked);
        verify(menu.open, "several can be ticked in a row");
        verify(hidden.activeFocus);
        compare(chosen.count, 1);
        mouseClick(hidden);
        verify(!hidden.checked);
        verify(menu.open);
        compare(chosen.count, 2);
    }

    function test_a_radio_item_picks_itself_alone_and_closes() {
        openFromKeys(4);
        verify(row("date").activeFocus);
        keyClick(Qt.Key_Space);
        verify(row("date").checked);
        verify(!row("name").checked, "only one radio is chosen");
        verify(!menu.open);
        compare(chosen.count, 1);
        verify(row("control").activeFocus);
    }

    function test_a_chosen_option_shows_a_filled_10px_square() {
        Prefs.theme = "dark";
        menu.openAt(0);
        for (const name of ["name", "date", "hidden"]) {
            const check = findChild(row(name), "check");
            verify(check.visible, name);
            compare(check.width, 10);
            compare(check.height, 10);
            compare(check.border.width, 1);
            compare(check.border.color, Tokens.color.textPrimary);
            compare(check.color, row(name).checked ? Tokens.color.textPrimary : Qt.color("transparent"), name);
        }
        verify(!findChild(row("open"), "check").visible, "a plain item has no square");
        const label = findChild(row("name"), "label");
        compare(label.x, Tokens.spaceM + 10 + Tokens.spaceS, "the label follows the square after space-s");
    }

    function test_a_disabled_item_is_greyed_says_why_in_its_label_and_does_nothing() {
        openFromKeys(2);
        const print = row("print");
        const label = findChild(print, "label");
        compare(label.text, "print (needs a printer)");
        compare(label.color, Tokens.color.disabled);
        compare(print.Accessible.name, "print (needs a printer)");
        keyClick(Qt.Key_Return);
        verify(menu.open, "Enter does nothing");
        mouseClick(print);
        verify(menu.open, "nor does a click");
        compare(chosen.count, 0);
    }

    function test_rows_take_the_density_s_row_height_with_the_key_hint_at_the_end() {
        for (const density of ["compact", "comfortable"]) {
            Prefs.density = density;
            menu.openAt(0);
            const open = row("open");
            compare(open.height, Tokens.controlHeight, density);
            const label = findChild(open, "label");
            compare(label.x, Tokens.spaceM);
            compare(label.font.pixelSize, Tokens.fontSizeS);
            compare(label.color, Tokens.color.textPrimary);
            const key = findChild(open, "key");
            compare(key.x + key.width, open.width - Tokens.spaceM);
            compare(key.font.pixelSize, Tokens.fontSizeXxs);
            compare(key.color, Tokens.color.textContrastHigh);
            menu.close(false);
        }
    }

    function test_groups_are_parted_by_a_hairline_and_named_by_a_label() {
        menu.openAt(0);
        const separator = row("separator");
        compare(separator.height, 1 + 2 * Tokens.spaceXs);
        const hairline = separator.children[0];
        compare(hairline.y, Tokens.spaceXs);
        compare(hairline.height, 1);
        compare(hairline.color, Tokens.color.textContrastLow);
        const groupLabel = row("groupLabel");
        compare(groupLabel.font.pixelSize, Tokens.fontSizeXs);
        compare(groupLabel.font.weight, Tokens.fontWeightSemibold);
        compare(groupLabel.color, Tokens.color.textContrastHigh);
        compare([groupLabel.topPadding, groupLabel.rightPadding, groupLabel.bottomPadding, groupLabel.leftPadding], [Tokens.spaceS + groupLabel.lineBoxTop, Tokens.spaceM, Tokens.spaceXs + groupLabel.lineBoxBottom, Tokens.spaceM], "s m xs m around its line box");
        compare(groupLabel.lineHeight, Tokens.lineHeightCompact * Tokens.fontSizeXs);
        compare(groupLabel.height, Tokens.spaceS + Tokens.lineHeightCompact * Tokens.fontSizeXs + Tokens.spaceXs);
    }

    function test_the_focused_row_shows_the_ring_inside_and_the_hover_colour() {
        openFromKeys(1);
        const rename = row("rename");
        compare(findChild(rename, "tint").color, Tokens.color.hover);
        const ring = rename.children.find(child => child instanceof FocusRing);
        verify(ring.visible);
        compare(ring.offset, -2);
        compare(ring.border.color, Tokens.color.focus);
        compare(ring.x, 0, "a 2px ring just inside the row's edge");
        compare(ring.width, rename.width);
        keyClick(Qt.Key_Down);
        verify(!ring.visible);
        verify(!findChild(rename, "tint").visible);
    }

    function test_a_long_menu_scrolls_the_focused_row_into_view() {
        const longMenu = createTemporaryObject(longMenuComponent, testCase);
        longMenu.openAt(0);
        const scroller = findChild(longMenu, "scroller");
        compare(scroller.contentY, 0);
        keyClick(Qt.Key_End);
        const last = findChild(longMenu, "run 29");
        verify(last.activeFocus);
        const top = last.mapToItem(scroller, 0, 0).y;
        verify(top >= 0 && top + last.height <= scroller.height, `the last row is in view at ${top}`);
        keyClick(Qt.Key_Home);
        compare(findChild(longMenu, "run 0").mapToItem(scroller, 0, 0).y, 0, "and back up, as focus scrolls on the web");
    }

    function test_an_enabled_row_takes_the_hover_colour_under_the_pointer() {
        menu.openAt(0);
        // The rows' column lays out at polish.
        waitForRendering(menu);
        const tint = name => findChild(row(name), "tint");
        mouseMove(row("rename"));
        verify(tint("rename").visible);
        compare(tint("rename").color, Tokens.color.hover);
        mouseMove(row("print"));
        verify(!tint("print").visible, "never on a disabled row");
        verify(!tint("rename").visible, "only the row under the pointer");
        mouseMove(row("control"));
        verify(!tint("print").visible && !tint("rename").visible);
    }

    // A test cannot send an auto-repeated key, so it hands the menu one shaped like it.
    function test_a_held_key_chooses_once() {
        openFromKeys(-1);
        const hidden = row("hidden");
        const space = repeat => ({ key: Qt.Key_Space, text: " ", modifiers: Qt.NoModifier, isAutoRepeat: repeat });
        verify(menu.handleKey(space(true)), "the menu still takes the repeat");
        verify(!hidden.checked);
        compare(chosen.count, 0);
        menu.handleKey(space(false));
        verify(hidden.checked);
        compare(chosen.count, 1);
    }

    function test_hidden_rows_are_passed_over() {
        openFromKeys(1);
        verify(row("rename").activeFocus);
        keyClick(Qt.Key_Down);
        verify(row("print").activeFocus, "the arrows skip a hidden row");
        keyClick(Qt.Key_A);
        verify(row("print").activeFocus, "and so does a letter");
        verify(!menu.items().includes(row("archive")));
    }

    function test_a_key_hint_keeps_space_s_and_space_l_from_the_label() {
        menu.openAt(0);
        const open = row("open");
        const label = findChild(open, "label");
        const key = findChild(open, "key");
        compare(open.implicitWidth, 2 * Tokens.spaceM + label.implicitWidth + Tokens.spaceS + Tokens.spaceL + key.implicitWidth);
        const name = row("name");
        compare(name.implicitWidth, 2 * Tokens.spaceM + 10 + Tokens.spaceS + findChild(name, "label").implicitWidth, "no hint, no gap");
    }

    Component {
        id: markedRowComponent

        MenuItem {
            width: 200
            text: "headphones of the guest room"
            keyHint: "F3"

            Text {
                objectName: "mark"
                text: "80%"
            }
        }
    }

    function test_marks_stand_at_the_end_before_the_key_hint_and_the_words_are_cut_before_them() {
        const item = createTemporaryObject(markedRowComponent, testCase);
        const label = findChild(item, "label");
        const end = findChild(item, "end");
        const key = findChild(item, "key");
        verify(findChild(item, "mark").parent === end, "the row's children go to its end");
        tryCompare(end, "width", findChild(item, "mark").implicitWidth);
        compare(end.x + end.width, item.width - Tokens.spaceM - Tokens.spaceS - Tokens.spaceL - key.implicitWidth);
        compare(label.x + label.width, end.x - Tokens.spaceS);
        verify(label.truncated);
        compare(item.implicitWidth, 2 * Tokens.spaceM + label.implicitWidth + Tokens.spaceS + end.width + Tokens.spaceS + Tokens.spaceL + key.implicitWidth);
    }

    function test_while_a_menu_is_open_escape_is_not_free() {
        verify(KeyLayers.escapeIsFree(row("control")));
        menu.openAt(0);
        verify(!KeyLayers.escapeIsFree(row("control")));
        menu.close(false);
        verify(KeyLayers.escapeIsFree(row("control")));
    }
    // A 40px picture for the rows' icons.
    readonly property string picture: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACgAAAAoCAMAAAC7IEhfAAAAHlBMVEX///86dvBEffF4ofW5zvrs8v7///9Be/GcuvdVifLlkWmGAAAAAXRSTlMAQObYZgAAAI1JREFUOMu11UkOgCAQRFGaocH7X9iFMaKW5DvV+sWANEUIS+wyoY8NA9lGzaCk0AxKCg3mOYwpFy85xTGszde0OoCT95ku4d7tZQ+rH1M1bCfYJIx+TlQwCZgUzAJmBYuARUFXefVFvEa8a/wf8cnws8bTw+eRTzi/M39c17dVcaekvu9HXs287NHzMQN/Vg0WT30WoAAAAABJRU5ErkJggg=="

    Component {
        id: levelComponent

        Item {
            width: 1000
            height: 600

            Button {
                id: levelButton

                objectName: "control"
                text: "mail"
            }

            Button {
                objectName: "after"
                x: 200
                text: "after"
            }

            Menu {
                objectName: "menu"
                control: levelButton
                y: 80

                MenuItem { objectName: "plain"; text: "mark all read" }
                MenuItem { objectName: "mia"; lead: "Mia"; text: "Can we move the call?"; keyHint: "14:20"; icon: testCase.picture }
                MenuItem { objectName: "backups"; lead: "Backups"; text: "finished"; keyHint: "14:05" }
                MenuItem { objectName: "deeper"; text: "devices"; opensLevel: true }
                MenuItem { objectName: "off"; text: "quit"; dimmed: true }
            }
        }
    }

    property var wentBack: 0

    function levelMenu() {
        const level = createTemporaryObject(levelComponent, testCase);
        const levelled = findChild(level, "menu");
        levelled.back = () => {
            testCase.wentBack++;
        };
        levelled.backName = "mail";
        wentBack = 0;
        findChild(level, "control").forceActiveFocus();
        levelled.openAt(1);
        return levelled;
    }

    function test_an_icon_stands_first_in_its_row_and_every_text_in_the_menu_starts_at_one_edge() {
        const level = openedLevel();
        const mia = findChild(level, "mia");
        const plain = findChild(level, "plain");
        const edge = Tokens.spaceM + Geometry.iconSize + Tokens.spaceS;
        compare(findChild(plain, "label").x, edge, "a row without an icon keeps the edge");
        const icon = findChild(mia, "icon");
        compare(icon.x, Tokens.spaceM);
        compare(icon.width, 20);
        compare(icon.height, 20);
        compare(findChild(mia, "lead").x, edge);
        compare(findChild(mia, "label").x, edge + findChild(mia, "lead").implicitWidth + Tokens.spaceS);
    }

    function openedLevel() {
        const level = createTemporaryObject(levelComponent, testCase);
        findChild(level, "menu").open = true;
        return level;
    }

    function test_a_menu_without_icons_keeps_its_texts_at_the_usual_edge() {
        menu.open = true;
        compare(findChild(row("open"), "label").x, Tokens.spaceM);
        compare(findChild(row("open"), "icon").visible, false);
    }

    Component {
        id: boxWithIconComponent

        Menu {
            MenuItem { objectName: "synced"; kind: "checkbox"; checked: true; text: "sync"; icon: testCase.picture }
            MenuItem { objectName: "hidden"; kind: "checkbox"; text: "show hidden" }
            MenuItem { objectName: "pictured"; text: "open"; icon: testCase.picture }
            MenuItem { objectName: "plain"; text: "quit" }
        }
    }

    function test_a_box_with_its_own_icon_stands_before_it_and_every_row_keeps_the_box_s_room() {
        const boxed = createTemporaryObject(boxWithIconComponent, testCase);
        boxed.open = true;
        const part = (name, child) => findChild(findChild(boxed, name), child);
        const iconEdge = Tokens.spaceM + 10 + Tokens.spaceS;
        const edge = iconEdge + 20 + Tokens.spaceS;
        compare(part("synced", "check").x, Tokens.spaceM, "the box first");
        compare(part("synced", "icon").x, iconEdge, "then the icon, which a chosen row keeps");
        verify(part("synced", "icon").visible);
        compare(part("synced", "label").x, edge, "then the words");
        compare(part("hidden", "check").x, Tokens.spaceM, "a box without an icon stands where the other box does");
        compare(part("pictured", "icon").x, iconEdge);
        for (const name of ["hidden", "pictured", "plain"])
            compare(part(name, "label").x, edge, `${name} starts its words at the same edge`);
    }

    // Blue squares of 16 and 32px and a blue 40 × 20 picture as PNG.
    readonly property string smallPicture: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAFklEQVR42mOwKvtAEmIY1TCqYfhqAAByVKAQbSDPuAAAAABJRU5ErkJggg=="
    readonly property string largePicture: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mOwKvtAU8QwasGoBaMWjFowasGoBaMWjFowasGoBaMWDBULAIMpgFuqhFcIAAAAAElFTkSuQmCC"
    readonly property string widePicture: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACgAAAAUCAIAAABwJOjsAAAAJElEQVR42mOwKvswIIhh1OJRi0ctHrV41OJRi0ctHrV45FgMAMClFExPdwFpAAAAAElFTkSuQmCC"

    Component {
        id: picturesComponent

        Menu {
            MenuItem { objectName: "small"; text: "contacts"; icon: testCase.smallPicture }
            MenuItem { objectName: "large"; text: "calendar"; icon: testCase.largePicture }
            MenuItem { objectName: "wide"; text: "mail"; icon: testCase.widePicture }
            MenuItem { objectName: "plain"; text: "quit" }
        }
    }

    function test_a_picture_smaller_than_the_icon_field_stands_at_its_own_size_in_its_middle_and_a_larger_one_comes_down_to_it() {
        const pictured = createTemporaryObject(picturesComponent, testCase);
        pictured.open = true;
        const part = (name, child) => findChild(findChild(pictured, name), child);
        for (const name of ["small", "large", "wide"])
            tryCompare(part(name, "icon"), "status", Image.Ready);
        const shown = name => {
            const picture = part(name, "picture");
            const at = picture.mapToItem(part(name, "icon"), 0, 0);
            return [at.x, at.y, picture.width, picture.height];
        };
        compare(shown("small"), [2, 2, 16, 16], "the small one in the middle of its 20px field");
        compare(shown("large"), [0, 0, 20, 20]);
        compare(shown("wide"), [0, 5, 20, 10], "its proportions kept");
        for (const name of ["small", "large", "wide", "plain"]) {
            compare(part(name, "icon").width, Geometry.iconSize, name);
            compare(part(name, "label").x, Tokens.spaceM + Geometry.iconSize + Tokens.spaceS, `${name} starts its words at the edge`);
        }
    }

    Component {
        id: statingColumnComponent

        Column {
            property bool menuHasIcons: false
            property bool menuHasCheckWithIcon: false

            width: 300

            MenuItem { objectName: "plain"; text: "quit" }
            MenuItem { objectName: "pictured"; text: "open"; icon: testCase.picture }
        }
    }

    function test_a_column_that_says_for_all_its_rows_what_lines_up_their_texts_is_followed_and_no_row_reads_the_others() {
        const column = createTemporaryObject(statingColumnComponent, testCase);
        const label = name => findChild(findChild(column, name), "label");
        compare(label("plain").x, Tokens.spaceM, "no icon room, though a row beside it has an icon");
        column.menuHasIcons = true;
        compare(label("plain").x, Tokens.spaceM + Geometry.iconSize + Tokens.spaceS);
        column.menuHasCheckWithIcon = true;
        const edge = Tokens.spaceM + Geometry.menuCheck + Tokens.spaceS + Geometry.iconSize + Tokens.spaceS;
        compare(label("plain").x, edge, "the box's room too");
        compare(label("pictured").x, edge);
    }

    function test_a_hidden_box_with_an_icon_leaves_no_room_behind() {
        const boxed = createTemporaryObject(boxWithIconComponent, testCase);
        boxed.open = true;
        findChild(boxed, "synced").visible = false;
        const part = (name, child) => findChild(findChild(boxed, name), child);
        for (const name of ["hidden", "pictured", "plain"])
            compare(part(name, "label").x, Tokens.spaceM + 20 + Tokens.spaceS, name);
        compare(part("hidden", "check").x, Tokens.spaceM + (20 - 10) / 2, "the box stands where the icons do again");
    }

    function test_a_lead_word_is_semibold_and_sits_space_s_before_the_text() {
        const level = openedLevel();
        const backups = findChild(level, "backups");
        const lead = findChild(backups, "lead");
        const label = findChild(backups, "label");
        compare(lead.font.weight, Tokens.fontWeightSemibold);
        compare(label.font.weight, Font.Normal);
        compare(label.x, lead.x + lead.implicitWidth + Tokens.spaceS);
        compare(backups.Accessible.name, "Backups finished", "the lead is read with the text");
    }

    function test_icon_and_lead_widen_the_row() {
        const level = openedLevel();
        const mia = findChild(level, "mia");
        const key = findChild(mia, "key");
        compare(mia.implicitWidth, 2 * Tokens.spaceM + 20 + Tokens.spaceS + findChild(mia, "lead").implicitWidth + Tokens.spaceS + findChild(mia, "label").implicitWidth + Tokens.spaceS + Tokens.spaceL + key.implicitWidth);
    }

    function test_a_short_time_stands_where_the_key_hint_does() {
        const level = openedLevel();
        const mia = findChild(level, "mia");
        const key = findChild(mia, "key");
        compare(key.text, "14:20");
        verify(key.visible);
        compare(key.x + key.width, mia.width - Tokens.spaceM);
    }

    function test_while_a_deeper_level_stands_the_first_row_goes_back_and_says_whose_level_it_is() {
        const levelled = levelMenu();
        const back = findChild(levelled, "back");
        verify(back.visible);
        compare(back.isBack, true);
        compare(back.glyph, "", "the chevron, not an icon");
        compare(back.text, "back · mail");
        verify(levelled.items()[0] === back);
        mouseClick(back);
        compare(testCase.wentBack, 1);
        verify(levelled.open, "going back leaves the menu open");
    }

    function test_the_host_sets_the_word_of_the_back_row() {
        const levelled = levelMenu();
        levelled.backWord = "zurück";
        compare(findChild(levelled, "back").text, "zurück · mail");
        compare(findChild(levelled, "back").Accessible.name, "zurück · mail");
    }

    Component {
        id: backLevelComponent

        Menu {
            property bool withIcon: false
            property bool boxWithIcon: false

            back: () => {}
            backName: "mail"

            MenuItem { objectName: "compose"; text: "compose"; icon: withIcon ? testCase.picture : "" }
            MenuItem { objectName: "notify"; kind: "checkbox"; text: "notify"; icon: boxWithIcon ? testCase.picture : "" }
            MenuItem { objectName: "settings"; text: "settings" }
        }
    }

    function backLevel(withIcon: bool, boxWithIcon: bool): var {
        const level = createTemporaryObject(backLevelComponent, testCase, { withIcon, boxWithIcon });
        level.open = true;
        return level;
    }

    function test_the_back_row_starts_with_a_chevron_pointing_back_instead_of_an_icon() {
        const level = backLevel(false, false);
        const back = findChild(level, "back");
        const chevron = findChild(back, "chevron");
        verify(chevron.visible);
        compare(chevron.width, Geometry.chevronSize);
        compare(chevron.height, Geometry.chevronSize);
        compare(chevron.rotation, Geometry.chevronBackTurn);
        compare(chevron.x, Tokens.spaceM + Geometry.chevronBackNudge);
        compare(findChild(chevron, "top").height, Geometry.chevronStroke);
        compare(findChild(chevron, "right").width, Geometry.chevronStroke);
        const top = findChild(chevron, "top");
        const right = findChild(chevron, "right");
        compare(top.width, Geometry.chevronSize);
        compare(right.height, Geometry.chevronSize);
        compare([top.x, top.y], [0, 0], "one stroke along the top edge");
        compare([right.x, right.y], [Geometry.chevronSize - Geometry.chevronStroke, 0], "the other down the right edge");
        compare(chevron.y + chevron.height / 2, back.height / 2, "centred in the row");
        verify(!findChild(back, "glyph").visible, "no icon");
        compare(findChild(back, "label").x, Tokens.spaceM + Geometry.chevronSize + Tokens.spaceS, "the words follow the chevron");
    }

    function test_the_back_row_is_in_text_contrast_high_and_semibold_and_the_other_rows_are_not() {
        const level = backLevel(false, false);
        const label = findChild(findChild(level, "back"), "label");
        compare(label.color, Tokens.color.textContrastHigh);
        compare(label.font.weight, Tokens.fontWeightSemibold);
        compare(findChild(findChild(level, "back"), "chevron").color, Tokens.color.textContrastHigh, "the chevron follows the words");
        for (const stroke of ["top", "right"])
            compare(findChild(findChild(findChild(level, "back"), "chevron"), stroke).color, Tokens.color.textContrastHigh, `the  stroke follows the words`);
        const other = findChild(findChild(level, "settings"), "label");
        compare(other.color, Tokens.color.textPrimary);
        compare(other.font.weight, Font.Normal);
    }

    function test_the_back_row_has_no_line_below_and_keeps_its_height() {
        const level = backLevel(false, false);
        const back = findChild(level, "back");
        compare(findChild(back, "hairline"), null);
        compare(back.height, Tokens.controlHeight, "the row keeps its height");
    }

    function test_rows_without_icons_start_at_the_menu_s_edge_and_a_box_stands_before_its_word() {
        const level = backLevel(false, false);
        compare(findChild(findChild(level, "compose"), "label").x, Tokens.spaceM, "the back row's chevron makes no room for an icon");
        const notify = findChild(level, "notify");
        compare(findChild(notify, "check").x, Tokens.spaceM);
        compare(findChild(notify, "label").x, Tokens.spaceM + Geometry.menuCheck + Tokens.spaceS);
    }

    function test_when_a_row_has_an_icon_the_rows_share_one_edge_but_the_back_row_does_not_move() {
        const level = backLevel(true, false);
        const edge = Tokens.spaceM + Geometry.iconSize + Tokens.spaceS;
        compare(findChild(findChild(level, "compose"), "label").x, edge);
        compare(findChild(findChild(level, "settings"), "label").x, edge);
        compare(findChild(findChild(level, "back"), "label").x, Tokens.spaceM + Geometry.chevronSize + Tokens.spaceS, "it is no row with an icon");
    }

    function test_when_a_box_and_an_icon_share_a_row_the_back_row_keeps_no_room_for_the_box() {
        const level = backLevel(false, true);
        const boxEdge = Tokens.spaceM + Geometry.menuCheck + Tokens.spaceS;
        compare(findChild(findChild(level, "settings"), "label").x, boxEdge + Geometry.iconSize + Tokens.spaceS, "every row keeps the box's room");
        compare(findChild(findChild(level, "back"), "label").x, Tokens.spaceM + Geometry.chevronSize + Tokens.spaceS);
    }


    function test_without_a_deeper_level_there_is_no_back_row_and_left_does_nothing() {
        openFromKeys(0);
        verify(!findChild(menu, "back").visible);
        keyClick(Qt.Key_Left);
        verify(menu.open);
        verify(row("open").activeFocus);
    }

    function test_escape_and_left_go_back_instead_of_closing() {
        const levelled = levelMenu();
        keyClick(Qt.Key_Escape);
        compare(testCase.wentBack, 1);
        keyClick(Qt.Key_Left);
        compare(testCase.wentBack, 2);
        verify(levelled.open);
    }

    function test_enter_on_the_back_row_goes_back() {
        const levelled = levelMenu();
        levelled.focusAt(0);
        keyClick(Qt.Key_Return);
        compare(testCase.wentBack, 1);
        verify(levelled.open);
    }

    function test_choosing_a_row_that_opens_a_level_tells_the_host_and_leaves_the_menu_open() {
        const levelled = levelMenu();
        const told = createTemporaryObject(spy, testCase, { target: levelled });
        levelled.choose(findChild(levelled, "deeper"));
        compare(told.count, 1);
        verify(levelled.open);
    }

    // The chevron on as drawn: the bounds of its ink at the row's end, where nothing else stands in these rows, in the
    // row's own coordinates. The window is grabbed whole, as a grab of an item inside the menu misses where it stands.
    function onwardInk(row: Item): var {
        let surface = row;
        while (!(surface instanceof FloatSurface))
            surface = surface.parent;
        tryVerify(() => !findChild(surface, "comingIn").running, Tokens.durationShort * 4, "the menu has come in");
        waitForRendering(row);
        const reach = Tokens.spaceM + 3 * Geometry.chevronSize;
        const at = row.mapToItem(testCase, row.width - reach, 0);
        const area = { x: Math.round(at.x), y: Math.round(at.y), width: Math.round(reach), height: Math.round(row.height) };
        const ink = Ink.bounds(grabImage(testCase), area, row.ink, Tokens.color.bg);
        if (ink === null)
            return null;
        const dx = area.x - Math.round(row.width - reach);
        return { left: ink.left - dx, right: ink.right - dx, top: ink.top - area.y, bottom: ink.bottom - area.y };
    }

    function test_a_row_that_opens_a_level_ends_in_a_chevron_pointing_on_in_the_colour_of_its_words() {
        const deeper = findChild(openedLevel(), "deeper");
        const onward = findChild(deeper, "onward");
        verify(onward.visible);
        compare([onward.width, onward.height], [Geometry.chevronSize, Geometry.chevronSize]);
        compare(onward.rotation, Geometry.chevronOnTurn);
        compare(onward.x + onward.width, deeper.width - Tokens.spaceM - Geometry.chevronOnNudge, "at the end, set inwards");
        compare(onward.color, Tokens.color.textPrimary);
        const ink = onwardInk(deeper);
        verify(ink !== null, "it is drawn");
        const middle = deeper.width - Tokens.spaceM - Geometry.chevronOnNudge - Geometry.chevronSize / 2;
        // Turned 45° about its middle, the corner of its two strokes points on, half a diagonal from the middle.
        const tip = middle + Geometry.chevronSize / Math.SQRT2;
        verify(Math.abs(ink.right + 1 - tip) <= 1, `the tip at ${tip}, drawn to ${ink.right + 1}`);
        verify((ink.left + ink.right + 1) / 2 > middle, "it points on, not back");
        verify(ink.bottom - ink.top > ink.right - ink.left, "taller than wide, as a > is");
        verify(Math.abs((ink.top + ink.bottom + 1) / 2 - deeper.height / 2) <= 1, "centred in the row");
    }

    function test_a_row_without_a_level_has_no_chevron() {
        const plain = findChild(openedLevel(), "plain");
        verify(!findChild(plain, "onward").visible);
        compare(onwardInk(plain), null, "nothing is drawn at its end");
    }

    Component {
        id: onwardRowComponent

        MenuItem {
            text: "Nextcloud"
            opensLevel: true
        }
    }

    function test_the_chevron_stands_space_s_after_the_words_and_takes_the_colour_of_a_greyed_row() {
        const row = createTemporaryObject(onwardRowComponent, testCase);
        const label = findChild(row, "label");
        compare(row.implicitWidth, 2 * Tokens.spaceM + label.implicitWidth + Tokens.spaceS + Geometry.chevronSize);
        row.width = row.implicitWidth - Tokens.spaceL;
        verify(label.truncated, "the words are cut, the chevron stays");
        compare(label.x + label.width, row.width - Tokens.spaceM - Geometry.chevronSize - Tokens.spaceS);
        row.dimmed = true;
        compare(findChild(row, "onward").color, Tokens.color.disabled);
        for (const stroke of ["top", "right"])
            compare(findChild(findChild(row, "onward"), stroke).color, Tokens.color.disabled, `its ${stroke} stroke too`);
    }

    function test_a_key_hint_stands_space_s_before_the_chevron_and_is_cut_first_while_the_chevron_stays() {
        const row = createTemporaryObject(onwardRowComponent, testCase, { keyHint: "Synchronisiert" });
        const label = findChild(row, "label");
        const key = findChild(row, "key");
        const onwardEdge = row.width - Tokens.spaceM - Geometry.chevronSize;
        compare(row.implicitWidth, 2 * Tokens.spaceM + label.implicitWidth + Tokens.spaceS + Tokens.spaceL + key.implicitWidth + Tokens.spaceS + Geometry.chevronSize);
        compare(key.x + key.width, onwardEdge - Tokens.spaceS);
        verify(!key.truncated && !label.truncated);
        row.width = row.implicitWidth - key.implicitWidth / 2;
        verify(key.truncated, "the hint is cut");
        verify(!label.truncated, "the words stay whole");
        compare(key.x + key.width, row.width - Tokens.spaceM - Geometry.chevronSize - Tokens.spaceS, "it keeps its end");
        compare(key.x, label.x + label.implicitWidth + Tokens.spaceS + Tokens.spaceL, "and its gap to the words");
        verify(findChild(row, "onward").visible);
    }

    function test_a_dimmed_row_is_grey_with_the_apps_own_words_and_does_nothing() {
        const levelled = levelMenu();
        const told = createTemporaryObject(spy, testCase, { target: levelled });
        const off = findChild(levelled, "off");
        compare(findChild(off, "label").text, "quit", "no reason is made up");
        compare(findChild(off, "label").color, Tokens.color.disabled);
        levelled.choose(off);
        compare(told.count, 0);
    }

    function test_tab_closes_everything_even_in_a_deeper_level() {
        const levelled = levelMenu();
        keyClick(Qt.Key_Tab);
        verify(!levelled.open);
        compare(testCase.wentBack, 0);
    }

    function test_a_new_level_starts_on_its_first_row_after_the_back_row() {
        const levelled = levelMenu();
        levelled.focusLevelStart();
        verify(findChild(levelled, "plain").activeFocus);
        levelled.back = null;
        levelled.focusLevelStart();
        verify(findChild(levelled, "plain").activeFocus);
    }

    function test_after_going_back_the_focus_returns_to_the_row_the_level_was_entered_from() {
        const levelled = levelMenu();
        const origin = findChild(levelled, "backups");
        levelled.focusRow(origin);
        levelled.back = () => {
            levelled.back = null;
            levelled.focusRow(origin);
        };
        findChild(levelled, "plain").forceActiveFocus();
        keyClick(Qt.Key_Escape);
        verify(origin.activeFocus);
        compare(findChild(levelled, "back").visible, false);
        keyClick(Qt.Key_Escape);
        verify(!levelled.open, "at the top level Escape closes");
    }

    function test_a_menu_is_as_wide_while_closed_as_open_so_a_popup_made_from_it_does_not_resize_on_mapping() {
        const level = createTemporaryObject(levelComponent, testCase);
        const closed = findChild(level, "menu");
        const width = closed.implicitWidth;
        closed.back = () => {};
        closed.backName = "mail";
        const withBack = closed.implicitWidth;
        closed.open = true;
        compare(closed.implicitWidth, withBack);
        closed.back = null;
        closed.open = false;
        compare(closed.implicitWidth, width, "the back row only counts while it stands");
    }
}
