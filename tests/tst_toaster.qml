pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import Rekta
import "ContactSheets.js" as ContactSheets
import "Glide.js" as Glide

TestCase {
    id: testCase

    name: "Toaster"
    visible: true
    when: windowShown
    width: 800
    height: 840

    // A 40px app icon: a blue rounded square with a white dot.
    readonly property string appIcon: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACgAAAAoCAMAAAC7IEhfAAAAHlBMVEX///86dvBEffF4ofW5zvrs8v7///9Be/GcuvdVifLlkWmGAAAAAXRSTlMAQObYZgAAAI1JREFUOMu11UkOgCAQRFGaocH7X9iFMaKW5DvV+sWANEUIS+wyoY8NA9lGzaCk0AxKCg3mOYwpFy85xTGszde0OoCT95ku4d7tZQ+rH1M1bCfYJIx+TlQwCZgUzAJmBYuARUFXefVFvEa8a/wf8cnws8bTw+eRTzi/M39c17dVcaekvu9HXs287NHzMQN/Vg0WT30WoAAAAABJRU5ErkJggg=="
    // The wall clock the toasts run against, in ms.
    property double time: 0
    property var ends: []
    property var undone: []
    property Item scene
    property Toaster toaster

    Component {
        id: sceneComponent

        // A host: it routes the keys nobody took to the key layers, as the shell does from its root.
        Item {
            width: 800
            height: 600
            Keys.onPressed: event => KeyLayers.dispatch(event, Window.activeFocusItem)

            Toaster {
                objectName: "toaster"
                width: parent.width
                clock: () => testCase.time
            }

            Button {
                objectName: "trigger"
                y: 400
                text: "archive"
            }

            TextInput {
                objectName: "input"
                y: 500
                width: 200
                text: "name"
            }
        }
    }

    Component {
        id: sheetSceneComponent

        // A sheet stands in the modal layer above everything (platforms.md, "Layer").
        Item {
            width: 800
            height: 600

            Toaster {
                objectName: "toaster"
                width: parent.width
            }

            Rectangle {
                objectName: "sheet"
                anchors.fill: parent
                z: Tokens.layerFloat + 1
                color: Tokens.color.shading
            }
        }
    }

    // The toaster on the bar, as the shell wires them: it stands over a count, which gives way while the toaster says so.
    Component {
        id: countSceneComponent

        Item {
            id: counted

            property bool countInSight: true
            property int presses: 0

            width: 800
            height: 600

            Toaster {
                id: region

                objectName: "toaster"
                y: count.y - height
                width: parent.width
                clock: () => testCase.time
                countInSight: counted.countInSight
                trailingEdge: count.x + count.width
            }

            AppBarButton {
                id: count

                objectName: "count"
                x: 500
                y: 552
                icon: "bell"
                text: "messages"
                count: 3
                away: region.countAway
                onClicked: counted.presses++
            }
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    // The shell's host: its surface is mapped while a toast is open or leaving, and goes each time neither holds.
    Component {
        id: hostComponent

        QtObject {
            required property Toaster toaster
            readonly property bool shown: toaster !== null && (toaster.open !== null || toaster.leaving > 0)
            property int hidden: 0

            onShownChanged: {
                if (!shown)
                    hidden++;
            }
        }
    }

    readonly property easingCurve landing: ({ type: Easing.Bezier, bezierCurve: Tokens.easeLanding })
    readonly property easingCurve easeOut: ({ type: Easing.Bezier, bezierCurve: Tokens.easeOut })

    Component {
        id: nothingSpy

        SignalSpy {
            signalName: "nothingStays"
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop/);
        Prefs.motion = "off";
        time = 0;
        ends = [];
        undone = [];
        scene = createTemporaryObject(sceneComponent, testCase);
        toaster = findChild(scene, "toaster");
    }

    function cleanup() {
        Prefs.motion = "system";
        Prefs.theme = "system";
        Prefs.density = "auto";
        Tokens.moreContrast = false;
        Prefs.systemHasTouch = false;
    }

    function ending(label) {
        return reason => {
            testCase.ends = [...testCase.ends, `${label} ${reason}`];
        };
    }

    function undoing(label) {
        return () => {
            testCase.undone = [...testCase.undone, label];
        };
    }

    // The clock moves on and the toast takes its next step, as its timer would.
    function at(ms, toast) {
        time = ms;
        toast.step();
    }

    // Where a toast rests: space-s above its toaster's foot, which stands on the bar.
    function restingY(toast: Toast): real {
        return toast.toaster.height - Tokens.spaceS - toast.height;
    }

    function test_a_notifications_title_text_and_action_are_drawn_as_plain_words_whatever_markup_they_carry() {
        const markup = "<b>bold</b> <img src=\"http://127.0.0.1:1/pixel.png\"> <a href=\"http://127.0.0.1:1/x\">link</a>\nsecond line " + "w".repeat(5000);
        const act = { label: "<u>open</u><img src=\"http://127.0.0.1:1/a.png\">", run: () => {} };
        const toast = toaster.show(markup, { title: "<i>title</i><img src=\"http://127.0.0.1:1/t.png\">", act, notification: true });
        for (const name of ["title", "message", "messageLine", "actionLabel"]) {
            const part = findChild(toast, name);
            compare(part.textFormat, Text.PlainText, name);
        }
        compare(findChild(toast, "message").text, markup, "the words stay as they came");
        verify(findChild(toast, "message").lineCount <= Geometry.toastMaxLines, "a very long text still ends after the cut");
    }

    function test_a_very_long_action_label_ends_in_an_ellipsis_and_leaves_the_words_half_the_toast() {
        const label = "x".repeat(200);
        const toast = toaster.show("a very long sentence that says what happened in many words, and then some more words, so it wraps", { act: { label, run: () => {} } });
        const action = findChild(toast, "action");
        compare(action.width, Math.min(Geometry.toastMaxWidth, toaster.width - 2 * Tokens.spaceM) / 2);
        verify(findChild(toast, "actionLabel").truncated, "the label ends in an ellipsis");
        compare(action.Accessible.name, label, "the whole word is the name");
        compare(toast.width, Geometry.toastMaxWidth);
        verify(findChild(toast, "words").width >= toast.width / 2, "the words keep at least half the toast");
    }

    function test_in_a_narrow_region_a_long_action_takes_half_of_what_the_region_leaves_the_toast() {
        toaster.width = 400;
        const toast = toaster.show("a very long sentence that says what happened in many words, and then some more words, so it wraps", { act: { label: "x".repeat(200), run: () => {} } });
        compare(toast.width, 400 - 2 * Tokens.spaceM);
        compare(findChild(toast, "action").width, (400 - 2 * Tokens.spaceM) / 2);
    }

    function test_a_short_action_keeps_the_width_of_its_label() {
        const toast = toaster.show("3 messages archived", { act: { label: "open", run: () => {} } });
        const label = findChild(toast, "actionLabel");
        compare(findChild(toast, "action").width, Math.max(Tokens.controlHeight, label.implicitWidth + 2 * Tokens.spaceM));
        verify(!label.truncated);
    }

    function test_a_toast_stands_space_s_above_the_bar_flush_with_the_trailing_edge_it_is_given() {
        toaster.trailingEdge = 600;
        const toast = toaster.show("3 messages archived", {});
        compare(toast.x + toast.width, 600, "flush with the trailing edge");
        compare(toaster.height - toast.y - toast.height, Tokens.spaceS);
        compare(toast.height, Math.max(Tokens.controlHeight + Tokens.spaceXs, findChild(toast, "words").height));
        compare(toaster.implicitHeight, Tokens.spaceS + toast.height, "the host's window holds it");
        toast.text = "a very long sentence that says what happened in many words, and then some more words, so it wraps";
        compare(toast.width, Geometry.toastMaxWidth, "at most 32rem");
        compare(toast.x + toast.width, 600, "still flush when it grows");
        toaster.trailingEdge = 300;
        compare(toast.x, Tokens.spaceM, "never nearer than space-m to the region's leading side");
        toaster.trailingEdge = toaster.width;
        compare(toast.x + toast.width, toaster.width - Tokens.spaceM, "nor to its trailing side");
    }

    function test_hung_from_the_top_a_toast_stands_centred_space_m_below_it_and_comes_12px_from_above_with_a_fade() {
        toaster.hangsFromTop = true;
        toaster.trailingEdge = 600;
        Prefs.motion = "on";
        const toast = toaster.show("a very long sentence that says what happened in many words, and then some more words, so it wraps", {});
        compare(toast.width, Geometry.toastMaxWidth, "at most 32rem");
        compare(toast.x, (toaster.width - toast.width) / 2, "centred, whatever trailing edge it is given");
        compare(toast.y, Tokens.spaceM - Geometry.toastRise, "it starts 12px above its place");
        compare(toast.opacity, 0);
        tryVerify(() => toast.y === Tokens.spaceM, 2000);
        compare(toast.opacity, 1);
        compare(toaster.implicitHeight, Tokens.spaceM + toast.height, "the host's window holds it");
    }

    function test_a_success_is_the_plain_ink_strip_without_a_status() {
        Prefs.theme = "dark";
        const toast = toaster.show("schedule saved", {});
        compare(findChild(toast, "fill").color, Tokens.color.textPrimary);
        compare(findChild(toast, "fill").radius, 0);
        compare(findChild(toast, "message").color, Tokens.color.bg);
        compare(toast.Accessible.role, Accessible.Notification);
    }

    function test_an_error_toast_takes_the_error_fill_and_is_an_alert() {
        const toast = toaster.show("could not save the schedule: the server is offline", { status: "error", act: { label: "retry", run: () => {} } });
        compare(findChild(toast, "fill").color, Tokens.color.statusErrorTile);
        compare(findChild(toast, "message").color, Tokens.color.textPrimary);
        compare(toast.Accessible.role, Accessible.AlertMessage);
        compare(toaster.show("syncing paused", { status: "warning" }).Accessible.role, Accessible.Notification, "only an error is an alert");
    }

    function test_a_new_toast_replaces_the_open_one_and_comes_in_once_that_one_has_gone() {
        Prefs.motion = "on";
        const first = toaster.show("message archived", { onEnd: ending("first") });
        const second = toaster.show("message moved", { onEnd: ending("second") });
        compare(testCase.ends, ["first replaced"]);
        compare(toaster.open, second);
        verify(second.waiting, "it waits while the first leaves");
        verify(!second.visible);
        verify(first.visible, "the first is on its way out");
        tryVerify(() => second.visible, 1000);
        compare(toaster.leaving, 0);
        tryVerify(() => second.entry === 1, 2000);
    }

    function test_a_toast_dismissed_before_it_came_in_never_shows() {
        Prefs.motion = "on";
        toaster.show("message archived", {});
        const second = toaster.show("message moved", { onEnd: ending("second") });
        const third = toaster.show("message deleted", {});
        compare(testCase.ends, ["second replaced"]);
        tryVerify(() => third.visible, 1000);
        compare(toaster.open, third);
    }

    function test_the_same_key_with_undo_joins_the_open_toast_and_restarts_its_window() {
        const toast = toaster.show("1 message archived", { key: "archive", undo: undoing("first"), onEnd: ending("first") });
        at(3000, toast);
        compare(toast.seconds, 2);
        const joined = toaster.show("2 messages archived", { key: "archive", undo: undoing("both"), onEnd: ending("both") });
        compare(joined, toast);
        compare(toast.text, "2 messages archived");
        compare(testCase.ends, ["first merged"]);
        compare(toast.seconds, 5, "the window starts again");
        toast.undo();
        compare(testCase.undone, ["both"]);
        compare(testCase.ends, ["first merged", "both undone"]);
    }

    function test_the_same_key_without_undo_replaces_the_open_toast() {
        const toast = toaster.show("message archived", { key: "archive", undo: undoing("archive"), onEnd: ending("first") });
        verify(toaster.show("message archived", { key: "archive" }) !== toast);
        compare(testCase.ends, ["first replaced"]);
    }

    function test_a_plain_toast_goes_when_its_window_runs_out() {
        const toast = toaster.show("message archived", { onEnd: ending("toast") });
        compare(findChild(toast, "tick").interval, Tokens.durationToast, "no steps on the way");
        at(Tokens.durationToast - 1, toast);
        compare(toaster.open, toast);
        at(Tokens.durationToast, toast);
        compare(testCase.ends, ["toast expired"]);
        compare(toaster.open, null);
    }

    function test_an_undo_window_runs_out_as_a_line_and_is_spoken_in_seconds_without_a_figure() {
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete") });
        const tick = findChild(toast, "tick");
        const line = findChild(toast, "line");
        compare(toast.seconds, 5);
        compare(toast.announcement, "3 messages deleted, 5 seconds to undo");
        verify(!findChild(toast, "count"), "the undo toast shows no figure");
        compare(tick.interval, 1000);
        at(1300, toast);
        compare(toast.seconds, 4);
        compare(tick.interval, 700, "the next step falls on a whole second");
        compare(line.transform[0].xScale, 3700 / 5000);
        at(2000, toast);
        compare(toast.announcement, "3 messages deleted, 3 seconds to undo");
        compare(line.transform[0].xScale, 3000 / 5000);
    }

    function test_the_window_runs_on_the_wall_clock_and_a_late_step_catches_up_at_once() {
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete"), onEnd: ending("toast") });
        at(7000, toast);
        compare(testCase.ends, ["toast expired"]);
        compare(testCase.undone, []);
    }

    function test_hover_holds_the_window_and_letting_go_runs_out_what_was_left() {
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete"), onEnd: ending("toast") });
        at(2000, toast);
        mouseMove(toast, 10, 10);
        verify(toast.held);
        compare(toast.remaining, 3000);
        at(60000, toast);
        compare(toaster.open, toast, "held, the window does not run");
        compare(toast.seconds, 3);
        mouseMove(scene, 400, 300);
        verify(!toast.held);
        at(62999, toast);
        compare(toaster.open, toast);
        at(63000, toast);
        compare(testCase.ends, ["toast expired"]);
    }

    function test_a_toast_joined_while_it_is_held_stays_held_with_a_new_window() {
        const toast = toaster.show("1 message archived", { key: "archive", undo: undoing("first") });
        at(1000, toast);
        mouseMove(toast, 10, 10);
        verify(toast.held);
        toaster.show("2 messages archived", { key: "archive", undo: undoing("both") });
        compare(toast.remaining, 5000);
        at(30000, toast);
        compare(toaster.open, toast);
        compare(toast.seconds, 5);
    }

    function test_focus_holds_the_window() {
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete") });
        at(1000, toast);
        findChild(toast, "action").forceActiveFocus();
        verify(toast.held);
        at(30000, toast);
        compare(toaster.open, toast);
        findChild(scene, "trigger").forceActiveFocus();
        verify(!toast.held);
        compare(toast.deadline, 30000 + 4000);
    }

    function test_the_undo_word_is_the_hosts_and_ctrl_z_follows_it() {
        toaster.undoWord = "rückgängig";
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete") });
        compare(toast.actionLabel, "rückgängig");
        compare(findChild(toast, "action").Accessible.name, "rückgängig");
        findChild(scene, "trigger").forceActiveFocus();
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(testCase.undone, ["delete"]);
    }

    function test_the_action_undoes_and_ends_the_toast_as_undone() {
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete"), onEnd: ending("toast") });
        mouseClick(findChild(toast, "action"));
        compare(testCase.undone, ["delete"]);
        compare(testCase.ends, ["toast undone"]);
        compare(toaster.open, null);
    }

    function test_ctrl_z_undoes_while_the_window_is_open_except_in_a_text_field() {
        toaster.show("3 messages deleted", { undo: undoing("delete") });
        findChild(scene, "input").forceActiveFocus();
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(testCase.undone, [], "a field's own undo wins");
        findChild(scene, "trigger").forceActiveFocus();
        keyClick(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier);
        compare(testCase.undone, [], "Ctrl+Shift+Z is redo");
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(testCase.undone, ["delete"]);
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(testCase.undone, ["delete"], "the window has closed");
    }

    function test_ctrl_z_leaves_a_redo_toast_and_another_action_alone() {
        toaster.show("3 messages restored", { undo: undoing("redo"), action: "redo" });
        findChild(scene, "trigger").forceActiveFocus();
        keyClick(Qt.Key_Z, Qt.ControlModifier);
        compare(testCase.undone, []);
    }

    function test_escape_in_a_toast_dismisses_it_and_focus_returns_to_where_it_came_from() {
        const trigger = findChild(scene, "trigger");
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete"), from: trigger, onEnd: ending("toast") });
        findChild(toast, "action").forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(testCase.ends, ["toast dismissed"]);
        compare(testCase.undone, []);
        verify(trigger.activeFocus);
    }

    function test_escape_outside_the_toast_leaves_it_alone() {
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete") });
        findChild(scene, "trigger").forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(toaster.open, toast);
    }

    function test_a_toast_on_its_way_out_takes_no_click() {
        Prefs.motion = "on";
        let runs = 0;
        const toast = toaster.show("could not load the jobs", { act: { label: "reload", run: () => { runs++; } }, onEnd: ending("toast") });
        tryVerify(() => toast.entry === 1, 2000);
        toaster.dismiss();
        verify(findChild(toast, "passage").leaving);
        mouseClick(findChild(toast, "action"));
        compare(runs, 0);
        compare(testCase.ends, ["toast dismissed"]);
    }

    function test_a_replaced_toast_that_keeps_focus_takes_no_key() {
        Prefs.motion = "on";
        let runs = 0;
        const toast = toaster.show("could not load the jobs", { act: { label: "reload", run: () => { runs++; } } });
        tryVerify(() => toast.entry === 1, 2000);
        findChild(toast, "action").forceActiveFocus();
        toaster.show("message archived", {});
        verify(findChild(toast, "action").activeFocus, "no `from` to return focus to");
        keyClick(Qt.Key_Return);
        compare(runs, 0);
    }

    function test_a_plain_action_runs_without_a_countdown_and_ends_the_toast_as_acted() {
        let reloaded = false;
        const toast = toaster.show("could not load the jobs", { status: "error", act: { label: "reload", run: () => { reloaded = true; } }, onEnd: ending("toast") });
        verify(!findChild(toast, "count"));
        verify(!findChild(toast, "line").visible);
        compare(findChild(toast, "tick").interval, Tokens.durationToast, "it stays its usual time");
        findChild(toast, "action").forceActiveFocus();
        keyClick(Qt.Key_Return);
        verify(reloaded);
        compare(testCase.ends, ["toast acted"]);
    }

    function test_the_undo_line_runs_along_the_foot_and_shrinks_toward_the_action() {
        const toast = toaster.show("3 messages deleted", { undo: undoing("delete") });
        const line = findChild(toast, "line");
        compare(line.height, 2);
        compare(line.x, Tokens.spaceXs);
        compare(line.y + line.height, toast.height - Tokens.spaceXs);
        compare(line.width, toast.width - 2 * Tokens.spaceXs);
        compare(line.transform[0].origin.x, line.width, "its trailing end stays");
        compare(line.color, findChild(toast, "message").color);
    }

    function test_an_app_icon_stands_at_the_front_of_the_strip() {
        const plain = toaster.show("message archived", {});
        verify(!findChild(plain, "appIcon").visible);
        compare(findChild(plain, "message").leftPadding, Tokens.spaceM);
        const toast = toaster.show("see you soon", { icon: testCase.appIcon });
        const icon = findChild(toast, "appIcon");
        const message = findChild(toast, "message");
        verify(icon.visible);
        compare(icon.width, 20);
        compare(icon.mapToItem(toast, 0, 0).x, Tokens.spaceM);
        fuzzyCompare(icon.mapToItem(toast, 0, 0).y, (toast.height - 20) / 2, 0.5, "centred on the strip");
        compare(message.mapToItem(toast, 0, 0).x + message.leftPadding, Tokens.spaceM + 20 + Tokens.spaceS);
    }

    // A 40 × 20 picture: red, blue and green stripes of 10, 20 and 10px. A square crop from its middle is all blue.
    readonly property string widePicture: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACgAAAAUCAIAAABwJOjsAAAALUlEQVR4nGO4aW+PB1mVfSAb2W+IwoMYRi0etXjU4lGLRy0etXjU4lGLR47FADgIlz0RQ3NbAAAAAElFTkSuQmCC"

    function test_a_toast_with_a_title_has_it_in_semibold_above_a_text_of_two_lines_that_ends_in_an_ellipsis() {
        const long = "a long message body that says what happened in many words, and then some more words, so that it needs a third line to be said, and a fourth line besides, because a message may run on and on and on until nobody reads it to the end";
        const toast = toaster.show(long, { title: "Mia", icon: testCase.appIcon });
        const heading = findChild(toast, "title");
        const message = findChild(toast, "message");
        verify(heading.visible);
        compare(heading.text, "Mia");
        compare(heading.font.weight, Tokens.fontWeightSemibold);
        compare(message.font.weight, Tokens.fontWeightRegular);
        verify(message.mapToItem(toast, 0, 0).y >= heading.mapToItem(toast, 0, 0).y + heading.height, "the text is below the title");
        compare(message.lineCount, 2);
        verify(message.truncated, "the third line ends in an ellipsis");
        compare(message.elide, Text.ElideRight);
        compare(toast.height, findChild(toast, "words").height);
    }

    function test_a_toast_names_its_sender_in_a_small_line_above_the_title_and_says_it_first() {
        const toast = toaster.show("Bring the second chapter.", { title: "Book club at seven", sender: "Calendar", icon: testCase.appIcon });
        const sender = findChild(toast, "sender");
        const heading = findChild(toast, "title");
        compare(sender.text, "Calendar");
        compare(sender.font.pixelSize, Tokens.fontSizeXxs);
        compare(sender.font.weight, Tokens.fontWeightRegular);
        compare(sender.y + sender.height, heading.y, "the title follows the line");
        compare(findChild(toast, "message").y, heading.y + heading.height);
        compare(toast.spoken, "Calendar. Book club at seven. Bring the second chapter.");
        compare(toast.height, findChild(toast, "words").height);
    }

    function test_a_toast_without_a_sender_is_as_high_as_it_was_and_has_no_line() {
        const plain = toaster.show("Bring the second chapter.", { title: "Book club at seven" });
        const height = plain.height;
        const sender = findChild(plain, "sender");
        verify(!sender.visible);
        compare(findChild(plain, "title").y, 0);
        plain.leave(false, "dismissed");
        const named = toaster.show("Bring the second chapter.", { title: "Book club at seven", sender: "Calendar" });
        verify(named.height > height, "the line makes it taller");
    }

    function test_a_sender_without_a_title_stands_above_the_text() {
        const toast = toaster.show("Bring the second chapter.", { sender: "Calendar" });
        const sender = findChild(toast, "sender");
        compare(findChild(toast, "message").y, sender.height);
        compare(toast.spoken, "Calendar. Bring the second chapter.");
    }

    function test_a_long_sender_stays_on_one_line_ends_in_an_ellipsis_and_is_still_read() {
        const name = "A calendar program with a very long name that goes on and on and on and on and on and on and on and on";
        const toast = toaster.show("Bring the second chapter.", { title: "Book club at seven", sender: name });
        const sender = findChild(toast, "sender");
        compare(sender.lineCount, 1);
        verify(sender.truncated);
        compare(sender.elide, Text.ElideRight);
        compare(toast.spoken.startsWith(name + ". "), true);
    }

    function test_the_sender_is_plain_text_on_one_line_whatever_it_holds() {
        const toast = toaster.show("ok", { title: "Hi", sender: "<b>Cal</b>\nendar\nthird" });
        const sender = findChild(toast, "sender");
        compare(sender.textFormat, Text.PlainText);
        compare(sender.lineCount, 1);
        const one = toaster.show("ok", { title: "Hi", sender: "Calendar" });
        compare(findChild(one, "sender").height, sender.height);
    }

    function test_the_sender_line_keeps_the_toast_s_top_padding_and_the_title_gives_its_own_up() {
        const toast = toaster.show("ok", { title: "Hi", sender: "Calendar" });
        const sender = findChild(toast, "sender");
        compare(sender.topPadding, Tokens.spaceS + Tokens.spaceXs + sender.lineBoxTop);
        compare(findChild(toast, "title").topPadding, findChild(toast, "title").lineBoxTop);
    }

    function test_a_sender_longer_than_the_words_widens_the_toast_to_hold_it() {
        const toast = toaster.show("ok", { title: "Hi", sender: "A calendar program with a long name" });
        const sender = findChild(toast, "sender");
        verify(!sender.truncated, "it has the room");
        verify(toast.width >= sender.implicitWidth);
    }

    function test_the_whole_text_is_announced_and_named_even_where_it_is_cut() {
        const long = "a long message body that says what happened in many words, and then some more words, so that it needs a third line to be said, and a fourth line besides, because a message may run on and on and on until nobody reads it to the end";
        const toast = toaster.show(long, { title: "Mia" });
        compare(toast.announcement, `Mia. ${long}`);
        compare(toast.Accessible.name, `Mia. ${long}`);
        compare(toast.spoken, toast.Accessible.name);
        compare(findChild(toast, "message").text, long);
    }

    // Qt's wrapped implicitWidth would follow the toast's width, which follows the words' width: the words measure
    // single-line copies instead.
    function test_the_words_are_measured_on_single_line_copies_not_on_the_wrapped_text() {
        const toast = toaster.show("a long message body that says what happened in many words, and then some more", { title: "Mia" });
        const words = findChild(toast, "words");
        const message = findChild(toast, "message");
        const copy = findChild(toast, "messageLine");
        copy.text = "a copy of another length";
        compare(words.implicitWidth, copy.implicitWidth + message.leftPadding + message.rightPadding);
        copy.text = message.text;
        const natural = words.implicitWidth;
        toaster.width = 300;
        compare(words.implicitWidth, natural, "the toaster's width does not reach it");
        compare(message.lineCount, 2);
    }

    function test_a_long_title_ends_after_two_lines_in_an_ellipsis_as_the_text_under_it_does_and_all_of_it_is_still_read() {
        const title = "Mia Lindqvist, Jonas Berg, Lea Hoffmann, Noah Weber, Emma Schulz and four others in the planning group for the review of the release on Thursday afternoon";
        const long = "a long message body that says what happened in many words, and then some more words, so that it needs a third line to be said";
        toaster.width = 360;
        const toast = toaster.show(long, { title, icon: testCase.appIcon, notification: true, open: { run: () => {} } });
        const heading = findChild(toast, "title");
        const message = findChild(toast, "message");
        compare(heading.lineCount, 2);
        verify(heading.truncated, "the title's third line ends in an ellipsis");
        compare(heading.elide, Text.ElideRight);
        compare(heading.text, title, "the cut is only visual");
        compare(message.lineCount, 2, "the text under it is still cut after two lines");
        verify(message.truncated);
        compare(message.y, heading.height, "the text starts under the title's last line");
        compare(toast.height, findChild(toast, "words").height);
        compare(toast.Accessible.name, `${title}. ${long}`);
        compare(toast.announcement, `${title}. ${long}`);
        compare(findChild(toast, "open").Accessible.name, `${title}. ${long}`);
    }

    function test_a_notification_without_a_title_ends_its_text_after_two_lines_and_all_of_it_is_still_read() {
        const long = "a long message body that says what happened in many words, and then some more words, so that it needs a third line to be said, and a fourth line besides, because a message may run on and on and on until nobody reads it to the end";
        toaster.width = 360;
        const toast = toaster.show(long, { icon: testCase.appIcon, notification: true });
        const message = findChild(toast, "message");
        verify(!findChild(toast, "title").visible);
        compare(message.lineCount, 2);
        verify(message.truncated, "the third line ends in an ellipsis");
        compare(message.text, long, "the cut is only visual");
        compare(toast.Accessible.name, long);
        compare(toast.announcement, long);
    }

    function test_a_toast_of_the_product_s_own_without_a_title_keeps_its_whole_text_even_beside_an_icon() {
        const long = "a long message body that says what happened in many words, and then some more words, so that it needs a third line to be said, and a fourth line besides, because a message may run on and on and on until nobody reads it to the end";
        const message = findChild(toaster.show(long, { icon: testCase.appIcon }), "message");
        verify(message.lineCount > 2);
        verify(!message.truncated);
    }

    function test_an_undo_toast_announces_its_window_after_the_whole_text() {
        const toast = toaster.show("3 messages deleted", { title: "Mail", undo: undoing("delete") });
        compare(toast.announcement, "Mail. 3 messages deleted, 5 seconds to undo");
    }

    function test_a_tag_stands_at_the_end_of_the_text_before_the_action_which_stays_last() {
        const untagged = toaster.show("lunch at noon?", { title: "anna" });
        verify(!findChild(untagged, "tag").visible);
        compare(findChild(untagged, "message").rightPadding, Tokens.spaceM);
        for (const act of [null, { label: "retry", run: () => {} }]) {
            const toast = toaster.show("the disk is full", { title: "backup", icon: testCase.appIcon, tag: "urgent", act });
            const tag = findChild(toast, "tag");
            const words = findChild(toast, "words");
            const action = findChild(toast, "action");
            const at = tag.mapToItem(toast, 0, 0);
            verify(tag.visible);
            compare(tag.word, "urgent");
            compare(findChild(words, "message").rightPadding, Tokens.spaceS, "space-s between the text and the tag");
            compare(findChild(words, "title").rightPadding, Tokens.spaceS);
            compare(at.x, words.x + words.width, "right after the text");
            compare(at.x + tag.width + Tokens.spaceM, action.x, "space-m before the action, or the end without one");
            compare(action.x + action.width, toast.width, "the action stays last");
            fuzzyCompare(at.y + tag.height / 2, toast.height / 2, 0.5, "centred on the strip");
            compare(toast.width, words.x + words.implicitWidth + tag.width + Tokens.spaceM + action.width, "the toast makes room for it");
        }
    }

    function contrast(a: color, b: color): real {
        const channel = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        const luminance = colour => 0.2126 * channel(colour.r) + 0.7152 * channel(colour.g) + 0.0722 * channel(colour.b);
        return (Math.max(luminance(a), luminance(b)) + 0.05) / (Math.min(luminance(a), luminance(b)) + 0.05);
    }

    function test_in_the_ink_toast_a_neutral_tag_s_word_and_square_take_the_toast_s_text_colour_and_the_square_an_edge_in_it() {
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const toast = toaster.show("lunch at noon?", { title: "anna", tag: "urgent" });
            const tag = findChild(toast, "tag");
            const ground = findChild(toast, "fill").color;
            const word = findChild(tag, "word").color;
            const mark = findChild(tag, "mark");
            const edge = findChild(tag, "edge");
            compare(tag.status, "", "neutral: urgency is not a status");
            compare(word, toast.ink, theme);
            compare(mark.color, toast.ink, `${theme}: the neutral square`);
            verify(edge.visible, theme);
            compare(edge.color, Qt.color("transparent"));
            compare(edge.border.color, toast.ink);
            compare(edge.border.width, 1);
            compare(edge.width, Geometry.tagMark + 2, "a ring outside the square");
            compare(edge.mapToItem(mark, 0, 0).x, -1);
            verify(contrast(word, ground) >= 4.5, `${theme}: the word reads on the ink`);
            verify(contrast(mark.color, ground) >= 3, `${theme}: the square keeps 3:1 on the ink`);
        }
    }

    function test_under_more_contrast_the_neutral_square_in_the_ink_toast_takes_the_colour_of_its_words() {
        Tokens.moreContrast = true;
        const toast = toaster.show("lunch at noon?", { tag: "urgent" });
        compare(findChild(findChild(toast, "tag"), "mark").color, toast.ink);
    }

    function test_in_a_toast_with_a_status_a_tag_reads_on_the_fill_as_on_a_tile() {
        Tokens.moreContrast = true;
        const toast = toaster.show("could not save the schedule", { status: "error", tag: "urgent" });
        const tag = findChild(toast, "tag");
        compare(findChild(tag, "word").color, Tokens.color.textPrimary);
        compare(findChild(tag, "mark").color, Tokens.color.textContrastMedium);
        verify(!findChild(tag, "edge").visible);
    }

    function test_a_tag_is_said_first_though_it_stands_last() {
        const toast = toaster.show("lunch at noon?", { title: "anna", tag: "urgent", open: { run: () => {} } });
        compare(toast.Accessible.name, "urgent. anna. lunch at noon?");
        compare(toast.announcement, toast.Accessible.name);
        compare(findChild(toast, "open").Accessible.name, toast.Accessible.name);
        compare(toaster.show("lunch at noon?", { tag: "urgent" }).Accessible.name, "urgent. lunch at noon?");
    }

    function test_a_held_key_presses_the_text_once() {
        let presses = 0;
        const toast = toaster.show("see you soon", { open: { run: () => {} } });
        for (const isAutoRepeat of [false, true, true])
            toast.activateOnKey({ key: Qt.Key_Return, isAutoRepeat }, () => { presses++; });
        compare(presses, 1);
    }

    function test_a_text_without_open_is_plain_text_and_cannot_take_focus() {
        const toast = toaster.show("see you soon", { act: { label: "reply", run: () => {} } });
        const text = findChild(toast, "open");
        verify(!text.visible);
        verify(!text.activeFocusOnTab);
    }

    function test_a_press_on_the_text_runs_open_once_and_ends_the_toast_as_acted() {
        let runs = 0;
        const toast = toaster.show("see you soon", { title: "Mia", open: { run: () => { runs++; } }, onEnd: ending("toast") });
        mouseClick(findChild(toast, "open"));
        compare(runs, 1);
        compare(testCase.ends, ["toast acted"]);
    }

    function test_enter_and_space_on_the_text_run_open_once_each() {
        for (const key of [Qt.Key_Return, Qt.Key_Space])
            pressTextWith(key);
    }

    function pressTextWith(key) {
        let runs = 0;
        const toast = toaster.show("see you soon", { open: { run: () => { runs++; } }, onEnd: ending(`key ${key}`) });
        findChild(toast, "open").forceActiveFocus();
        verify(findChild(toast, "open").activeFocus);
        keyClick(key);
        compare(runs, 1);
        keyClick(key);
        compare(runs, 1, "the toast is going and takes no second press");
        toaster.leaving = 0;
    }

    function test_a_text_that_is_going_takes_no_press() {
        Prefs.motion = "on";
        let runs = 0;
        const toast = toaster.show("see you soon", { open: { run: () => { runs++; } }, onEnd: ending("toast") });
        tryVerify(() => toast.entry === 1, 2000);
        toaster.dismiss();
        verify(findChild(toast, "passage").leaving);
        mouseClick(findChild(toast, "open"));
        compare(runs, 0);
        compare(testCase.ends, ["toast dismissed"]);
    }

    function test_the_text_control_tints_with_hover_and_its_focus_ring_sits_space_xs_inside_where_the_action_s_sits_ten() {
        const toast = toaster.show("see you soon", { open: { run: () => {} }, act: { label: "reply", run: () => {} } });
        const text = findChild(toast, "open");
        const tint = findChild(text, "press");
        compare(tint.opacity, 0);
        compare(tint.color, Tokens.color.hover);
        mouseMove(text, 20, 10);
        tryCompare(tint, "opacity", 1);
        text.forceActiveFocus(Qt.TabFocusReason);
        const ring = Array.from(text.children).find(child => child instanceof FocusRing);
        verify(ring.visible);
        compare(ring.x + ring.border.width, Tokens.spaceXs, "its inner edge lies space-xs inside");
        compare(ring.ink, findChild(toast, "message").color);
        const action = findChild(toast, "action");
        action.forceActiveFocus(Qt.TabFocusReason);
        const actionRing = Array.from(action.children).find(child => child instanceof FocusRing);
        compare(actionRing.x + actionRing.border.width, Geometry.toastFocusInset);
    }

    function test_the_text_comes_before_the_action_in_the_tab_order() {
        const toast = toaster.show("see you soon", { open: { run: () => {} }, act: { label: "reply", run: () => {} } });
        findChild(toast, "open").forceActiveFocus();
        verify(findChild(toast, "open").nextItemInFocusChain(true) === findChild(toast, "action"));
    }

    function test_a_toast_that_stays_does_not_run_out_and_has_no_countdown_line() {
        const toast = toaster.show("battery low", { stays: true, undo: undoing("x"), onEnd: ending("toast") });
        verify(!findChild(toast, "tick").running);
        verify(!findChild(toast, "line").visible);
        at(Tokens.durationToast * 10, toast);
        compare(toaster.open, toast);
        compare(testCase.ends, []);
    }

    function test_a_toast_that_stays_ends_by_escape_as_dismissed() {
        const toast = toaster.show("battery low", { stays: true, open: { run: () => {} }, onEnd: ending("toast") });
        findChild(toast, "open").forceActiveFocus();
        keyClick(Qt.Key_Escape);
        compare(testCase.ends, ["toast dismissed"]);
    }

    function test_a_toast_that_stays_ends_by_dismiss_and_by_its_action() {
        let toast = toaster.show("battery low", { stays: true, onEnd: ending("first") });
        toaster.dismiss();
        compare(testCase.ends, ["first dismissed"]);
        toaster.leaving = 0;
        toast = toaster.show("battery low", { stays: true, act: { label: "close", run: () => {} }, onEnd: ending("second") });
        mouseClick(findChild(toast, "action"));
        compare(testCase.ends, ["first dismissed", "second acted"]);
    }

    function test_a_new_toast_replaces_one_that_stays() {
        const first = toaster.show("battery low", { stays: true, onEnd: ending("first") });
        toaster.show("saved", {});
        compare(testCase.ends, ["first replaced"]);
    }

    // A toast that stands has no window: notifications, as the shell shows a critical one.
    function standing(options) {
        return toaster.show("the disk is full", Object.assign({ title: "backup", stays: true, open: { run: () => testCase.ends.push("opened") }, act: { label: "retry", run: () => testCase.ends.push("retried") }, onEnd: ending("toast") }, options));
    }

    function test_a_toast_that_stays_ends_in_a_quiet_close_button_after_its_action_as_high_as_the_toast() {
        const toast = standing({});
        const close = findChild(toast, "close");
        const action = findChild(toast, "action");
        verify(close.visible);
        compare(close.x + close.width, toast.width, "last, at the toast's trailing end");
        compare(action.x + action.width, close.x, "right after the action");
        compare(close.y, 0);
        compare(close.height, toast.height);
        compare(close.width, Tokens.controlHeight, "an icon button is square at control-height");
        const glyph = findChild(close, "glyph");
        compare(glyph.name, "close");
        compare(glyph.size, Geometry.iconSize);
        compare(glyph.color, toast.ink, "in the toast's ink, as the action's word");
        compare(glyph.x, Math.round((close.width - glyph.width) / 2), "centred on whole pixels");
        compare(glyph.y, Math.round((close.height - glyph.height) / 2));
        compare(findChild(close, "divider"), null, "only the action has a divider");
        compare(close.Accessible.role, Accessible.Button);
        compare(close.Accessible.name, "dismiss");
        const words = findChild(toast, "words");
        compare(words.x + words.width + action.width + close.width, toast.width, "the words give it room");
    }

    function test_the_close_button_is_named_by_the_host_s_word_and_never_below_the_touch_target_on_a_touch_system() {
        toaster.dismissWord = "entfernen";
        // Compact, where the control height lies below the touch target.
        Prefs.density = "compact";
        Prefs.systemHasTouch = true;
        const close = findChild(standing({}), "close");
        compare(close.Accessible.name, "entfernen");
        verify(Tokens.controlHeight < Tokens.touchTarget);
        compare(close.width, Tokens.touchTarget);
        Prefs.systemHasTouch = false;
        compare(close.width, Tokens.controlHeight);
    }

    function test_a_toast_with_a_window_has_no_close_button_and_its_action_stays_last() {
        for (const options of [{ act: { label: "reply", run: () => {} } }, { undo: undoing("delete") }, { open: { run: () => {} } }]) {
            const toast = toaster.show("see you soon", options);
            tryCompare(toast, "waiting", false);
            const close = findChild(toast, "close");
            verify(!close.visible, JSON.stringify(Object.keys(options)));
            compare(close.width, 0);
            verify(!close.activeFocusOnTab, "nothing to tab to");
            const action = findChild(toast, "action");
            compare(action.x + action.width, toast.width);
            toaster.dismiss();
        }
    }

    function test_the_close_button_sends_a_standing_toast_away_as_dismissed_and_runs_nothing() {
        const toast = standing({});
        mouseClick(findChild(toast, "close"));
        compare(testCase.ends, ["toast dismissed"], "neither its text nor its action ran");
        compare(toaster.open, null);
    }

    function test_after_the_action_tab_reaches_the_close_button_and_space_or_enter_press_it_once() {
        for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter]) {
            testCase.ends = [];
            const toast = standing({});
            verify(findChild(toast, "action").nextItemInFocusChain(true) === findChild(toast, "close"));
            findChild(toast, "close").forceActiveFocus(Qt.TabFocusReason);
            keyPress(key);
            keyRelease(key);
            compare(testCase.ends, ["toast dismissed"], `key ${key}`);
            toaster.leaving = 0;
        }
    }

    function test_the_close_button_tints_on_hover_and_rings_on_focus_where_the_action_does() {
        const toast = standing({});
        const close = findChild(toast, "close");
        const tint = findChild(close, "press");
        compare(tint.opacity, 0);
        mouseMove(close, close.width / 2, close.height / 2);
        tryCompare(tint, "opacity", 1, 1000);
        compare(tint.color, Tokens.color.hover);
        compare(tint.radius, 0);
        compare(tint.topRightRadius, 0);
        close.forceActiveFocus(Qt.TabFocusReason);
        const ring = Array.from(close.children).find(child => child instanceof FocusRing);
        verify(ring.visible);
        compare(ring.x + ring.border.width, Geometry.toastFocusInset, "its inner edge lies where the action's does");
        compare(ring.border.color, toast.ink);
    }

    function test_a_standing_toast_on_its_way_out_takes_no_click_on_its_close_button() {
        Prefs.motion = "on";
        const toast = standing({});
        tryVerify(() => toast.entry === 1, 2000);
        toaster.dismiss();
        mouseClick(findChild(toast, "close"));
        compare(testCase.ends, ["toast dismissed"]);
    }

    function test_reaching_a_standing_toast_focuses_its_text_and_holds_the_keys_until_escape_sends_it_away() {
        const toast = standing({});
        verify(toaster.reach());
        compare(toaster.reached, toast);
        verify(findChild(toast, "open").activeFocus, "its first control");
        keyClick(Qt.Key_Tab);
        verify(findChild(toast, "action").activeFocus);
        keyClick(Qt.Key_Tab);
        verify(findChild(toast, "close").activeFocus);
        keyClick(Qt.Key_Escape);
        compare(testCase.ends, ["toast dismissed"]);
        compare(toaster.reached, null, "the keys go back");
    }

    function test_reaching_a_standing_toast_without_a_pressable_text_focuses_its_action_or_its_close_button() {
        let toast = standing({ open: null });
        verify(toaster.reach());
        verify(findChild(toast, "action").activeFocus);
        toaster.dismiss();
        toaster.leaving = 0;
        toast = standing({ open: null, act: null });
        verify(toaster.reach());
        verify(findChild(toast, "close").activeFocus);
    }

    function test_reaching_finds_nothing_without_a_standing_toast() {
        const none = createTemporaryObject(nothingSpy, testCase, { target: toaster });
        verify(!toaster.reach(), "none open");
        compare(none.count, 1, "and it says so");
        toaster.show("saved", { act: { label: "show", run: () => {} } });
        verify(!toaster.reach(), "one with a window");
        compare(none.count, 2);
        compare(toaster.reached, null);
        Prefs.motion = "on";
        const waiting = standing({});
        verify(waiting.waiting);
        verify(!toaster.reach(), "one still waiting to come in");
        compare(none.count, 2, "there is one, only not in reach yet");
        compare(toaster.reached, null);
    }

    function test_a_reached_toast_lets_go_of_the_keys_whatever_ends_it() {
        const ways = {
            "its action": ["toast acted", "retried"],
            "its text": ["toast acted", "opened"],
            "a toast replacing it": ["toast replaced"],
            "escape": ["toast dismissed"]
        };
        for (const end of Object.keys(ways)) {
            testCase.ends = [];
            standing({});
            toaster.reach();
            if (end === "its action")
                keyClick(Qt.Key_Tab);
            if (end === "a toast replacing it")
                toaster.show("saved", {});
            else if (end === "escape")
                keyClick(Qt.Key_Escape);
            else
                keyClick(Qt.Key_Return);
            compare(testCase.ends, ways[end]);
            compare(toaster.reached, null, end);
            toaster.dismiss();
            toaster.leaving = 0;
        }
    }

    function test_the_host_keeps_a_toast_shown_from_its_standing_frame_until_it_has_gone_whatever_ends_it() {
        Prefs.motion = "on";
        const host = createTemporaryObject(hostComponent, testCase, { toaster: toaster });
        const ways = {
            "its window running out": toast => at(Tokens.durationToast, toast),
            "escape": () => keyClick(Qt.Key_Escape),
            "its text": () => keyClick(Qt.Key_Return),
            "its action": () => {
                keyClick(Qt.Key_Tab);
                keyClick(Qt.Key_Return);
            },
            "its close button": toast => mouseClick(findChild(toast, "close")),
            "its app closing it": () => toaster.dismiss()
        };
        for (const way of Object.keys(ways)) {
            time = 0;
            // Away from the toast, which holds its window while hovered.
            mouseMove(scene, 1, scene.height - 1);
            const toast = way === "its window running out" ? toaster.show("saved", { notification: true }) : standing({ notification: true });
            tryVerify(() => toast.entry === 1, 2000, `${way}: it stands`);
            if (toast.stays)
                verify(toaster.reach(), way);
            host.hidden = 0;
            ways[way](toast);
            verify(toast.done, `${way} ends it`);
            compare(host.hidden, 0, `${way}: still shown as it starts to leave`);
            tryCompare(toaster, "leaving", 0, 1000, way);
            compare(host.hidden, 1, `${way}: hidden once it has gone`);
        }
        const replaced = standing({ notification: true });
        tryVerify(() => replaced.entry === 1, 2000);
        host.hidden = 0;
        const next = toaster.show("saved", { notification: true });
        tryVerify(() => next.entry === 1, 2000);
        compare(host.hidden, 0, "shown all the way from the replaced toast to the next one standing");
    }

    // A toast at a fraction of a pixel is drawn blurred; pixel tests put it on the grid.
    function onWholePixels(toast) {
        toaster.width = toast.width + 200;
        toaster.trailingEdge = toast.width + 100;
        compare(toast.x, 100);
    }

    function test_a_picture_in_the_icon_field_is_cropped_to_a_square_not_squeezed() {
        const toast = toaster.show("see you soon", { icon: testCase.widePicture });
        const picture = findChild(toast, "appIcon");
        tryCompare(findChild(picture, "image"), "status", Image.Ready, 5000, "the cropped one shows");
        onWholePixels(toast);
        compare(findChild(picture, "image").fillMode, Image.PreserveAspectCrop);
        compare(picture.width, 20);
        compare(picture.height, 20);
        waitForRendering(picture);
        const shot = grabImage(scene);
        const origin = picture.mapToItem(scene, 0, 0);
        for (const [x, y] of [[1, 1], [10, 10], [18, 18]])
            compare(shot.pixel(origin.x + x, origin.y + y), Qt.color("#3a76f0"), `pixel ${x},${y} is from the middle stripe`);
    }

    // A blue 16 × 16 square.
    readonly property string smallPicture: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWg2AAAAFklEQVR42mOwKvtAEmIY1TCqYfhqAAByVKAQbSDPuAAAAABJRU5ErkJggg=="

    function test_a_picture_smaller_than_the_icon_field_stands_at_its_own_size_in_its_middle_with_the_corners_at_its_edge() {
        const toast = toaster.show("see you soon", { icon: testCase.smallPicture });
        const icon = findChild(toast, "appIcon");
        tryCompare(icon, "status", Image.Ready);
        onWholePixels(toast);
        compare(icon.width, 20, "the field keeps its size");
        const picture = findChild(icon, "picture");
        verify(picture.visible);
        compare(picture.width, 16);
        compare(picture.height, 16);
        compare(picture.mapToItem(icon, 0, 0), Qt.point(2, 2));
        compare(findChild(icon, "corners").width, 16 + 2 * Tokens.radiusTile);
        waitForRendering(icon);
        const shot = grabImage(scene);
        const origin = icon.mapToItem(scene, 0, 0);
        for (const [x, y] of [[2, 2], [17, 2], [2, 17], [17, 17], [1, 10], [10, 1], [18, 10]])
            verify(shot.pixel(origin.x + x, origin.y + y).g < 0.25, `pixel ${x},${y} is the ground: a cut corner or the field beside the picture`);
        for (const [x, y] of [[4, 4], [10, 2], [2, 10], [17, 10], [10, 17], [15, 15]])
            compare(shot.pixel(origin.x + x, origin.y + y), Qt.color("#3a76f0"), `pixel ${x},${y} is picture`);
    }

    function test_a_larger_picture_fills_the_field_with_the_corners_at_the_field_s_edge() {
        const toast = toaster.show("see you soon", { icon: testCase.widePicture });
        const icon = findChild(toast, "appIcon");
        tryCompare(icon, "status", Image.Ready);
        verify(!findChild(icon, "picture").visible, "the picture at its own size gives way to the cropped one");
        tryCompare(findChild(icon, "image"), "status", Image.Ready, 5000, "the cropped one shows");
        compare(findChild(icon, "corners").width, 20 + 2 * Tokens.radiusTile);
    }

    function test_the_picture_has_the_tile_s_corners_in_the_strip_s_own_ground() {
        const toast = toaster.show("see you soon", { icon: testCase.widePicture });
        const picture = findChild(toast, "appIcon");
        tryCompare(findChild(picture, "image"), "status", Image.Ready, 5000, "the cropped one shows");
        onWholePixels(toast);
        compare(Tokens.radiusTile, 2);
        waitForRendering(picture);
        const shot = grabImage(scene);
        const origin = picture.mapToItem(scene, 0, 0);
        for (const [x, y] of [[0, 0], [19, 0], [0, 19], [19, 19]])
            verify(shot.pixel(origin.x + x, origin.y + y).g < 0.25, `corner ${x},${y} is cut to the ground, not the picture`);
        for (const [x, y] of [[2, 2], [17, 2], [2, 17], [17, 17], [10, 0], [0, 10]])
            compare(shot.pixel(origin.x + x, origin.y + y), Qt.color("#3a76f0"), `pixel ${x},${y} is picture`);
    }

    // Holds a toast on its way and checks it at even steps of it: toast-rise below its place and faded by what is left.
    function checkWay(toast: Toast) {
        findChild(toast, "passage").pause();
        for (const entry of [0, 0.25, 0.5, 0.75, 1]) {
            toast.entry = entry;
            fuzzyCompare(toast.y, restingY(toast) + (1 - entry) * Geometry.toastRise, 0.001, `at ${entry}`);
            fuzzyCompare(toast.opacity, entry, 0.001, `at ${entry}: it fades alongside`);
        }
    }

    function test_a_toast_rises_12px_from_below_its_place_with_a_fade_over_duration_moderate_on_ease_landing() {
        Prefs.motion = "on";
        const toast = toaster.show("message archived", {});
        compare(toast.entry, 0, "it starts below its place, unseen");
        compare(Geometry.toastRise, 12);
        checkWay(toast);
        findChild(toast, "passage").halt();
        toast.entry = 0;
        const stray = Glide.strayOnWay(testCase, toast, "entry", () => findChild(toast, "passage").arrive(), 1, Tokens.durationModerate, landing);
        verify(stray < 0.03, `strays ${stray}`);
    }

    function test_a_toast_leaves_the_way_it_came_over_duration_quick_on_ease_out() {
        Prefs.motion = "on";
        const toast = toaster.show("message archived", {});
        tryVerify(() => arrived(toast), 3000);
        toaster.dismiss();
        checkWay(toast);
        findChild(toast, "passage").halt();
        toast.entry = 1;
        const stray = Glide.strayOnWay(testCase, toast, "entry", () => findChild(toast, "passage").leave(), 0, Tokens.durationQuick, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
        tryCompare(toaster, "leaving", 0, 1000);
    }

    function test_a_toast_dismissed_as_it_comes_turns_round_where_it_stands() {
        Prefs.motion = "on";
        const toast = toaster.show("message archived", {});
        findChild(toast, "passage").halt();
        toast.entry = 0.8;
        const stray = Glide.strayOnWay(testCase, toast, "entry", () => toaster.dismiss(), 0, 0.8 * Tokens.durationQuick, easeOut);
        verify(stray < 0.03, `strays ${stray}`);
        tryCompare(toaster, "leaving", 0, 1000);
    }

    function test_under_reduced_motion_toasts_come_and_go_at_once_and_the_window_still_runs() {
        const first = toaster.show("message archived", { undo: undoing("archive") });
        compare(first.entry, 1);
        compare(first.y, restingY(first));
        compare(findChild(first, "tick").interval, 1000, "the wall clock keeps running");
        compare(first.total, 5000);
        const second = toaster.show("message moved", {});
        verify(!second.waiting, "the first has gone at once");
        compare(second.y, restingY(second));
        compare(toaster.leaving, 0);
    }

    // The toaster over a count that gives way while it says so, as the shell wires them.
    function makeCountScene(properties) {
        const counted = createTemporaryObject(countSceneComponent, testCase, properties);
        return { scene: counted, toaster: findChild(counted, "toaster"), count: findChild(counted, "count") };
    }

    // A toast has come in once its way up has run to its end.
    function arrived(toast: Toast): bool {
        return !toast.waiting && !findChild(toast, "passage").arriving && toast.entry === 1;
    }

    function test_a_notification_s_toast_comes_in_once_its_count_is_turn_overlap_through_its_way_out() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const toast = region.show("lunch at noon?", { title: "anna", notification: true });
        verify(count.away, "the count gives way");
        const out = findChild(count, "giveWayRun");
        verify(out.running);
        verify(toast.waiting, "the toast waits for it");
        const handOver = findChild(region, "handOver");
        verify(handOver.running);
        compare(out.duration, 250, "duration-short");
        compare(handOver.interval, 188, "turn-overlap into its way out, 0.75 × 250ms");
        tryVerify(() => !toast.waiting, 1000);
        verify(findChild(toast, "passage").arriving, "then it rises");
        verify(count.away, "and the count stays away while it comes in");
    }

    function test_the_count_rises_back_once_its_notification_s_toast_has_come_in() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const toast = region.show("lunch at noon?", { title: "anna", notification: true });
        tryVerify(() => findChild(toast, "passage").arriving, 1000);
        verify(count.away, "away while the toast comes in");
        tryVerify(() => arrived(toast), 1000);
        verify(!count.away, "back as soon as the toast stands");
        const back = findChild(count, "giveWayRun");
        verify(back.running, "it rises back");
        compare(back.duration, 250, "duration-short");
        compare(region.open, toast, "the toast still stands");
        compare(toast.y, restingY(toast), "above the count");
        compare(findChild(count, "count").text, " 3", "with the current number");
    }

    function test_the_count_stays_while_its_notification_s_toast_goes_down_behind_the_bar_whether_it_runs_out_is_pressed_or_dismissed() {
        Prefs.motion = "on";
        for (const end of ["runs out", "pressed", "dismissed"]) {
            const { toaster: region, count } = makeCountScene({});
            const toast = region.show("lunch at noon?", { notification: true, open: { run: () => {} } });
            tryVerify(() => arrived(toast), 1000, end);
            const moves = createTemporaryObject(spyComponent, testCase, { target: count, signalName: "awayChanged" });
            if (end === "pressed")
                toast.pressText();
            else if (end === "dismissed")
                region.dismiss();
            else
                at(Tokens.durationToast, toast);
            verify(findChild(toast, "passage").leaving, `${end}: it glides behind the bar`);
            verify(!findChild(region, "countBack").running, `${end}: there is nothing to hand back`);
            tryCompare(region, "leaving", 0, 1000, end);
            compare(moves.count, 0, `${end}: the count never gave way again`);
            verify(!count.away, end);
        }
    }

    function test_a_notification_s_toast_that_runs_out_brings_in_its_new_count_with_a_peek_as_it_goes_down() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const toast = region.show("lunch at noon?", { notification: true, onEnd: reason => { if (reason === "expired") count.count++; } });
        tryVerify(() => arrived(toast), 1000);
        at(Tokens.durationToast, toast);
        compare(count.count, 4, "it counts as unseen");
        verify(!count.away);
        verify(findChild(count, "peekRun").running, "the new number peeks in, as a live tile's news");
        tryCompare(region, "leaving", 0, 1000);
        compare(findChild(count, "count").text, " 4");
    }

    function test_a_notification_s_toast_that_is_pressed_or_dismissed_leaves_the_count_as_it_was() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        for (const end of ["press", "dismiss"]) {
            const toast = region.show("lunch at noon?", { notification: true, open: { run: () => {} }, onEnd: reason => { if (reason === "expired") count.count++; } });
            tryVerify(() => !toast.waiting, 1000, end);
            if (end === "press")
                toast.pressText();
            else
                region.dismiss();
            tryVerify(() => !count.away && region.leaving === 0, 1000, end);
            compare(count.count, 3, end);
        }
    }

    function test_a_critical_toast_that_stays_gives_the_count_back_once_it_has_come_in() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const toast = region.show("disk full", { title: "backup", tag: "dringend", stays: true, notification: true });
        tryVerify(() => findChild(toast, "passage").arriving, 1000);
        verify(count.away, "away while it comes in");
        tryVerify(() => arrived(toast), 1000);
        verify(!count.away, "back while it stands");
        verify(!toast.running, "it has no window");
        compare(region.open, toast, "it keeps standing");
    }

    function test_a_press_on_the_count_while_a_notification_s_toast_stands_reaches_it() {
        Prefs.motion = "on";
        const { scene, toaster: region, count } = makeCountScene({});
        const toast = region.show("lunch at noon?", { title: "anna", notification: true });
        tryVerify(() => arrived(toast), 1000);
        tryVerify(() => !findChild(count, "giveWayRun").running, 1000);
        mouseClick(count);
        compare(scene.presses, 1, "the bar opens the centre from this press");
        compare(region.open, toast, "the toast keeps standing");
    }

    function test_a_notification_s_toast_that_replaces_one_standing_comes_in_without_the_count_giving_way() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const first = region.show("lunch at noon?", { notification: true });
        tryVerify(() => arrived(first), 1000);
        const moves = createTemporaryObject(spyComponent, testCase, { target: count, signalName: "awayChanged" });
        const second = region.show("on my way", { notification: true });
        verify(!count.away, "the count stays");
        verify(!findChild(region, "handOver").running, "the second waits only for the first's way down");
        tryVerify(() => arrived(second), 1000);
        compare(moves.count, 0, "it never moved");
        compare(region.leaving, 0);
    }

    function test_a_notification_s_toast_that_replaces_a_standing_toast_of_the_shell_s_own_makes_the_count_give_way() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const undo = region.show("meldung entfernt", { undo: () => {} });
        tryVerify(() => arrived(undo), 1000);
        verify(!count.away);
        const toast = region.show("lunch at noon?", { notification: true });
        verify(count.away, "the count gives way");
        verify(toast.waiting, "the toast waits for it");
    }

    function test_the_count_keeps_on_its_way_out_when_a_notification_s_toast_replaces_one_still_waiting_for_it() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const first = region.show("lunch at noon?", { notification: true });
        // Held, so that the first still waits however late the test gets to the second.
        findChild(region, "handOver").stop();
        const face = findChild(count, "face");
        tryVerify(() => face.opacity < 1, 1000, "the face is on its way out");
        verify(first.waiting);
        const before = face.opacity;
        const back = createTemporaryObject(spyComponent, testCase, { target: count, signalName: "awayChanged" });
        const second = region.show("on my way", { notification: true });
        compare(back.count, 0, "the count never came back between them");
        verify(face.opacity <= before, "the face does not jump back");
        tryVerify(() => !second.waiting, 1000);
        verify(count.away, "away while the second comes in");
        tryVerify(() => arrived(second), 1000);
        verify(!count.away, "back once it stands");
    }

    function test_a_notification_s_toast_that_ends_while_it_waits_for_its_count_hands_the_count_back_at_once() {
        Prefs.motion = "on";
        for (const next of ["nothing", "undo"]) {
            const { toaster: region, count } = makeCountScene({});
            const toast = region.show("lunch at noon?", { notification: true });
            // Held, so that it still waits however late the test gets to its end.
            findChild(region, "handOver").stop();
            verify(toast.waiting, next);
            if (next === "undo")
                region.show("meldung entfernt", { undo: () => {} });
            else
                region.dismiss();
            verify(!count.away, `${next}: it never rose, so there is no way down to wait for`);
            if (next === "undo")
                verify(!region.open.waiting, "the undo toast comes in at once");
        }
    }

    function test_a_notification_s_toast_dismissed_while_it_comes_in_hands_the_count_back_turn_overlap_into_its_way_down() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const toast = region.show("lunch at noon?", { notification: true });
        tryVerify(() => !toast.waiting, 1000);
        findChild(toast, "passage").pause();
        toast.entry = 0.8;
        region.dismiss();
        verify(count.away, "still away as the toast starts down");
        const countBack = findChild(region, "countBack");
        verify(countBack.running);
        compare(countBack.interval, 90, "turn-overlap into its way down, 0.75 × 0.8 × 150ms");
        tryVerify(() => !count.away, 1000);
        verify(findChild(count, "giveWayRun").running, "it comes back");
    }

    function test_a_notification_s_toast_that_ends_while_it_waits_behind_one_dismissed_as_it_came_in_leaves_the_count_to_that_one_s_way_down() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const first = region.show("lunch at noon?", { notification: true });
        tryVerify(() => !first.waiting, 1000);
        findChild(first, "passage").pause();
        first.entry = 0.8;
        region.dismiss();
        const second = region.show("on my way", { notification: true });
        verify(second.waiting, "the second waits for the first to go down");
        second.leave(false, "dismissed");
        verify(count.away, "still away while the first goes down");
        const countBack = findChild(region, "countBack");
        verify(countBack.running);
        compare(countBack.interval, 90);
        tryVerify(() => !count.away, 1000, "it comes back turn-overlap into that way");
    }

    // A notification's toast stands, the next replaces it, and that one ends while it waits for the first to go down.
    function endWhileTheOneBeforeGoesDown() {
        const scene = makeCountScene({});
        const first = scene.toaster.show("lunch at noon?", { notification: true });
        tryVerify(() => arrived(first), 1000);
        const second = scene.toaster.show("on my way", { notification: true });
        verify(second.waiting, "the second waits for the first to go down");
        second.leave(false, "dismissed");
        return Object.assign(scene, { first });
    }

    function test_a_notification_s_toast_that_ends_while_it_waits_behind_a_standing_one_leaves_the_count_in_sight() {
        Prefs.motion = "on";
        const { toaster: region, count } = endWhileTheOneBeforeGoesDown();
        verify(!count.away);
        verify(!findChild(region, "countBack").running, "there is nothing to hand back");
        tryCompare(region, "leaving", 0, 1000);
        verify(!count.away);
    }

    function test_a_notification_that_comes_while_the_one_before_still_goes_down_comes_in_without_the_count_giving_way() {
        Prefs.motion = "on";
        const { toaster: region, count } = endWhileTheOneBeforeGoesDown();
        const moves = createTemporaryObject(spyComponent, testCase, { target: count, signalName: "awayChanged" });
        const third = region.show("see you", { notification: true });
        tryVerify(() => arrived(third), 1000);
        compare(moves.count, 0, "it never moved");
        verify(!count.away);
    }

    function test_other_toasts_stand_in_the_same_place_and_the_count_stays() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({});
        const toast = region.show("meldung entfernt", { undo: () => {} });
        verify(!region.countAway);
        verify(!count.away);
        verify(!toast.waiting, "it comes in at once");
        compare(toast.x + toast.width, count.x + count.width, "over the count, flush with its trailing edge");
    }

    // A notification's toast travels its own height, the bar's and space-s: from below the bar to its place.
    function edgeTravel(toast: Toast): real {
        return toast.height + Tokens.appbarHeight + Tokens.spaceS;
    }

    function test_a_notification_s_toast_comes_whole_from_behind_the_bar_without_a_fade() {
        Prefs.motion = "on";
        const { toaster: region } = makeCountScene({ countInSight: false });
        const toast = region.show("lunch at noon?", { title: "anna", notification: true });
        findChild(toast, "passage").halt();
        toast.entry = 0;
        verify(toast.y >= region.height + Tokens.appbarHeight, "it starts below the bar, wholly out of sight");
        const stray = Glide.strayOnWay(testCase, toast, "entry", () => findChild(toast, "passage").arrive(), 1, Tokens.durationModerate, landing);
        verify(stray < 0.03, `over duration-moderate on ease-landing, strays ${stray}`);
        for (const entry of [0, 0.25, 0.5, 0.75, 1]) {
            toast.entry = entry;
            fuzzyCompare(toast.y, restingY(toast) + (1 - entry) * edgeTravel(toast), 0.001, `at ${entry}`);
            compare(toast.opacity, 1, `at ${entry}: no fade`);
        }
    }

    function test_a_notification_s_toast_goes_whole_behind_the_bar_over_duration_quick_on_ease_out_whether_it_runs_out_or_is_pressed() {
        Prefs.motion = "on";
        for (const end of ["runs out", "pressed"]) {
            const { toaster: region } = makeCountScene({ countInSight: false });
            const toast = region.show("lunch at noon?", { title: "anna", notification: true, open: { run: () => {} } });
            tryVerify(() => arrived(toast), 3000, end);
            const depths = [];
            toast.yChanged.connect(() => depths.push(toast.y));
            const below = region.height + Tokens.appbarHeight;
            const opacities = Glide.record(toast, "opacity");
            const stray = Glide.strayOnWay(testCase, toast, "entry", () => end === "pressed" ? toast.pressText() : at(Tokens.durationToast, toast), 0, Tokens.durationQuick, easeOut);
            verify(stray < 0.03, `${end}: strays ${stray}`);
            compare(opacities.length, 0, `${end}: no fade`);
            fuzzyCompare(depths[depths.length - 1], below, 0.001, `${end}: wholly below the bar`);
            compare(region.leaving, 0, end);
        }
    }

    function test_a_notification_s_toast_replaced_while_it_comes_in_goes_back_down_from_where_it_had_got_to() {
        Prefs.motion = "on";
        const { toaster: region } = makeCountScene({ countInSight: false });
        const first = region.show("lunch at noon?", { notification: true });
        findChild(first, "passage").pause();
        first.entry = 0.8;
        const stray = Glide.strayOnWay(testCase, first, "entry", () => region.show("on my way", { notification: true }), 0, 0.8 * Tokens.durationQuick, easeOut);
        verify(stray < 0.03, `it turns round where it stands, strays ${stray}`);
        compare(region.leaving, 0);
    }

    function test_a_notification_s_toast_comes_in_at_once_when_its_count_is_not_in_sight() {
        Prefs.motion = "on";
        const { toaster: region, count } = makeCountScene({ countInSight: false });
        const toast = region.show("lunch at noon?", { notification: true });
        verify(!toast.waiting);
        verify(findChild(toast, "passage").arriving);
    }

    function test_under_reduced_motion_a_notification_s_toast_stands_at_once_over_its_count_in_sight_and_the_window_still_runs() {
        const { toaster: region, count } = makeCountScene({});
        const moves = createTemporaryObject(spyComponent, testCase, { target: count, signalName: "awayChanged" });
        const toast = region.show("lunch at noon?", { notification: true });
        compare(moves.count, 2, "the count gave way and came back at once");
        verify(!count.away);
        compare(findChild(count, "face").opacity, 1, "in sight at once");
        verify(!toast.waiting, "the toast is in at once");
        compare(toast.entry, 1);
        compare(toast.y, restingY(toast), "in its place at once");
        compare(toast.total, Tokens.durationToast, "it still stands duration-toast");
        region.dismiss();
        compare(moves.count, 2, "it stays as the toast goes");
        compare(findChild(count, "face").opacity, 1);
        compare(region.leaving, 0);
    }

    function test_under_reduced_motion_a_notification_right_after_one_has_gone_makes_the_count_give_way_again() {
        const { toaster: region, count } = makeCountScene({});
        region.show("lunch at noon?", { notification: true });
        region.dismiss();
        compare(region.leaving, 0, "the first has gone, though it is not yet destroyed");
        const moves = createTemporaryObject(spyComponent, testCase, { target: count, signalName: "awayChanged" });
        region.show("on my way", { notification: true });
        compare(moves.count, 2, "the count gave way and came back at once");
    }

    function test_toasts_stay_on_their_layer_below_floating_surfaces_and_sheets() {
        compare(toaster.z, Tokens.layerToast);
        verify(toaster.z < Tokens.layerFloat);
        const sheetScene = createTemporaryObject(sheetSceneComponent, testCase);
        const below = findChild(sheetScene, "toaster");
        const toast = below.show("message archived", {});
        compare(toast.parent.parent, below, "it never moves to another layer");
        compare(sheetScene.childAt(toast.x + toast.width / 2, toast.y + toast.height / 2), findChild(sheetScene, "sheet"));
    }

    // The toasts follow the one current theme, so the sheet is drawn once per theme.
    function test_contact_sheet_of_toasts_and_banners_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            testCase.time = 0;
            const sheet = createTemporaryObject(contactSheetComponent, testCase);
            const plain = findChild(sheet, "plain").show("see you soon", { icon: testCase.appIcon, act: { label: "reply", run: () => {} } });
            const undo = findChild(sheet, "undo").show("3 messages deleted", { undo: () => {} });
            testCase.time = 2000;
            undo.step();
            findChild(sheet, "error").show("could not save the schedule: the server is offline", { status: "error", act: { label: "retry", run: () => {} } });
            findChild(sheet, "focused").show("message archived", { undo: () => {} });
            findChild(findChild(sheet, "focused").open, "action").forceActiveFocus();
            const titled = findChild(sheet, "titled").show("Can we move the call to Thursday afternoon? I have the whole morning booked and the afternoon is free, so any time after lunch works.", { title: "Mia Lindqvist, Jonas Berg, Lea Hoffmann and four others in the planning group for the review of the release on Thursday afternoon in the small room", icon: testCase.widePicture, open: { run: () => {} }, stays: true });
            findChild(sheet, "pressable").show("Backup finished", { title: "Backups", icon: testCase.appIcon, open: { run: () => {} }, act: { label: "show", run: () => {} } });
            findChild(findChild(sheet, "pressable").open, "open").forceActiveFocus(Qt.TabFocusReason);
            findChild(sheet, "standing").show("the disk is full", { title: "backup", tag: "urgent", icon: testCase.appIcon, stays: true, open: { run: () => {} }, act: { label: "retry", run: () => {} } });
            findChild(sheet, "longAction").show("Backup finished", { title: "Backups", icon: testCase.appIcon, open: { run: () => {} }, act: { label: "open the backup report in the browser and compare it with last week", run: () => {} } });
            findChild(sheet, "neutral").set("offline", true, { since: false });
            const fiveAfterTwo = new Date();
            fiveAfterTwo.setHours(14, 5, 0, 0);
            findChild(sheet, "warning").set("paused", true, { since: fiveAfterTwo });
            findChild(sheet, "alert").set("halted", true, { since: false });
            tryCompare(findChild(plain, "appIcon"), "status", Image.Ready);
            tryCompare(findChild(titled, "appIcon"), "status", Image.Ready);
            tryCompare(findChild(findChild(sheet, "standing").open, "appIcon"), "status", Image.Ready);
            waitForRendering(sheet);
            grabImage(sheet).save(`toast-sheet-${theme}.png`);
            // Focus is one at a time: the close button's ring on a second sheet.
            findChild(findChild(sheet, "standing").open, "close").forceActiveFocus(Qt.TabFocusReason);
            waitForRendering(sheet);
            grabImage(sheet).save(`toast-close-sheet-${theme}.png`);
            compare(plain.entry, 1, theme);
            sheet.destroy();
        }
    }

    Component {
        id: contactSheetComponent

        Rectangle {
            width: 800
            height: 840
            color: Tokens.color.bg

            Column {
                width: parent.width
                spacing: Tokens.spaceS

                Toaster {
                    objectName: "plain"
                    width: parent.width
                    clock: () => testCase.time
                }

                Toaster {
                    objectName: "undo"
                    width: parent.width
                    clock: () => testCase.time
                }

                Toaster {
                    objectName: "error"
                    width: parent.width
                    clock: () => testCase.time
                }

                Toaster {
                    objectName: "focused"
                    width: parent.width
                    clock: () => testCase.time
                }

                Toaster {
                    objectName: "titled"
                    width: parent.width
                    clock: () => testCase.time
                }

                Toaster {
                    objectName: "pressable"
                    width: parent.width
                    clock: () => testCase.time
                }

                Toaster {
                    objectName: "standing"
                    width: parent.width
                    clock: () => testCase.time
                }

                Toaster {
                    objectName: "longAction"
                    width: parent.width
                    clock: () => testCase.time
                }

                Banner {
                    objectName: "neutral"
                    width: parent.width
                    bannerStates: ({ offline: { word: "offline", text: "Changes are kept on this device and sent when the connection is back." } })
                }

                Banner {
                    objectName: "warning"
                    width: parent.width
                    bannerStates: ({ paused: { word: "paused", status: "warning", text: "Runs wait until you resume them.", action: "resume" } })
                }

                Banner {
                    objectName: "alert"
                    width: parent.width
                    bannerStates: ({ halted: { word: "halted", status: "error", alert: true, text: "Every run has stopped: the job server does not answer.", action: "retry now" } })
                }
            }
        }
    }

    function test_contact_sheet_of_a_tagged_toast_with_and_without_an_action_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            const sheet = createTemporaryObject(tagSheetComponent, testCase);
            const shown = [
                findChild(sheet, "alone").show("lunch at noon?", { title: "anna", icon: testCase.appIcon, tag: "dringend", open: { run: () => {} }, stays: true }),
                findChild(sheet, "acting").show("the disk is full", { title: "backup", icon: testCase.appIcon, tag: "dringend", open: { run: () => {} }, act: { label: "wiederholen", run: () => {} }, stays: true }),
                findChild(sheet, "wrapping").show("Can we move the call to Thursday afternoon? I have the whole morning booked and the afternoon is free.", { title: "Mia", icon: testCase.widePicture, tag: "dringend", open: { run: () => {} }, act: { label: "antworten", run: () => {} }, stays: true })
            ];
            shown.forEach(toast => tryCompare(findChild(toast, "appIcon"), "status", Image.Ready));
            waitForRendering(sheet);
            grabImage(sheet).save(`toast-tag-sheet-${theme}.png`);
            sheet.destroy();
        }
    }

    Component {
        id: tagSheetComponent

        Rectangle {
            width: 560
            height: 290
            color: Tokens.color.bg

            Column {
                width: parent.width
                spacing: Tokens.spaceS

                Repeater {
                    model: ["alone", "acting", "wrapping"]

                    Toaster {
                        required property string modelData

                        objectName: modelData
                        width: parent.width
                        clock: () => testCase.time
                    }
                }
            }
        }
    }

    // The way of a notification's toast, held at six moments: at rest, the count halfway out, the toast halfway in from
    // behind the bar, the count halfway back under the toast at rest, both at rest, and the toast halfway out behind the
    // bar with the count staying, its new number peeking in.
    function test_contact_sheet_of_a_notification_rising_from_its_count_and_falling_into_it_in_both_themes() {
        if (!ContactSheets.wanted)
            skip("contact sheets are built on demand");
        Prefs.motion = "on";
        for (const theme of ["light", "dark"]) {
            Prefs.theme = theme;
            testCase.time = 0;
            const sheet = createTemporaryObject(riseSheetComponent, testCase);
            for (let moment = 1; moment < 6; moment++)
                holdAt(findChild(sheet, `toaster ${moment}`), findChild(sheet, `count ${moment}`), moment);
            waitForRendering(sheet);
            grabImage(sheet).save(`toast-rise-sheet-${theme}.png`);
            sheet.destroy();
        }
    }

    // Takes the toaster and its count through the way up to `moment` and holds both there.
    function holdAt(region: Toaster, count: AppBarButton, moment: int) {
        const toast = region.show("lunch at noon?", { title: "anna", icon: testCase.appIcon, notification: true, open: { run: () => {} }, onEnd: reason => { if (reason === "expired") count.count++; } });
        const giveWay = findChild(count, "giveWayRun");
        if (moment === 1) {
            giveWay.pause();
            findChild(count, "giveWay").lift = -0.5;
            return;
        }
        giveWay.complete();
        findChild(region, "handOver").stop();
        region.beginNext();
        const passage = findChild(toast, "passage");
        if (moment === 2) {
            passage.pause();
            toast.entry = 0.5;
            return;
        }
        passage.complete();
        if (moment === 3) {
            giveWay.pause();
            findChild(count, "giveWay").lift = 0.5;
            return;
        }
        giveWay.complete();
        if (moment === 4)
            return;
        toast.leave(false, "expired");
        passage.pause();
        toast.entry = 0.5;
        findChild(count, "peekRun").pause();
    }

    Component {
        id: riseSheetComponent

        Rectangle {
            width: 800
            height: 480
            color: Tokens.color.surface

            Grid {
                columns: 2

                Repeater {
                    model: ["at rest", "the count goes", "the toast rises", "the count comes back", "it stands", "it goes down"]

                    delegate: Item {
                        id: moment

                        required property string modelData
                        required property int index

                        width: 400
                        height: 160

                        Text {
                            x: Tokens.spaceM
                            y: Tokens.spaceS
                            text: moment.modelData
                            font.family: Tokens.fontSans
                            font.features: Typeface.features
                            font.pixelSize: Tokens.fontSizeXs
                            color: Tokens.color.textContrastHigh
                        }

                        // Cut at the bar's edge, as the shell's surface is.
                        Toaster {
                            id: region

                            objectName: `toaster ${moment.index}`
                            clip: true
                            y: bar.y - height
                            width: parent.width
                            clock: () => testCase.time
                            countInSight: true
                            trailingEdge: count.x + count.width
                        }

                        AppBar {
                            id: bar

                            y: parent.height - height
                            width: parent.width
                            area: Qt.size(width, moment.height)

                            AppBarMiddle {
                                parts: ["konsole", "~/projects"]
                            }

                            AppBarButton {
                                id: count

                                objectName: `count ${moment.index}`
                                icon: "bell"
                                text: "messages"
                                count: 3
                                away: region.countAway
                            }

                            AppBarButton {
                                icon: "tune"
                                text: "controls"
                            }
                        }
                    }
                }
            }
        }
    }
}
