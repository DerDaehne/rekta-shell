import QtQuick
import QtTest
import State

TestCase {
    name: "FrontWindow"

    readonly property var primary: ({ name: "primary" })
    readonly property var portrait: ({ name: "portrait" })

    // A window as the shell's window model has it: on `screen`, on desktop "one", activated at `lastActivated` (ms).
    function window(title, screen, lastActivated, overrides) {
        return Object.assign({
            title: title,
            fullScreen: false,
            minimized: false,
            onAllDesktops: false,
            desktops: ["one"],
            lastActivated: lastActivated,
            stackingOrder: 0,
            isOn: other => other === screen
        }, overrides ?? {});
    }

    // A game in full screen on the primary screen, a launcher and a browser behind it, a chat on the portrait screen.
    function desk(overrides) {
        return [
            window("launcher", primary, 1000),
            window("game", primary, 3000, Object.assign({ fullScreen: true }, overrides ?? {})),
            window("browser", primary, 2000),
            window("chat", portrait, 500)
        ];
    }

    function frontTitle(windows, screen, desktop) {
        return Front.windowOn(windows, screen, desktop ?? "one")?.title ?? "";
    }

    function test_the_full_screen_window_stays_in_front_while_no_window_has_the_keyboard() {
        compare(frontTitle(desk(), primary), "game");
    }

    function test_a_window_activated_after_it_on_the_same_screen_comes_in_front() {
        const windows = desk();
        windows[2].lastActivated = 4000;
        compare(frontTitle(windows, primary), "browser");
    }

    function test_a_window_activated_on_another_screen_leaves_it_in_front() {
        const windows = desk();
        windows[3].lastActivated = 4000;
        compare(frontTitle(windows, primary), "game");
        compare(frontTitle(windows, portrait), "chat");
    }

    function test_a_minimised_window_is_never_in_front() {
        compare(frontTitle(desk({ minimized: true }), primary), "browser");
    }

    function test_a_minimised_window_last_activated_is_never_in_front_even_when_it_is_not_full_screen() {
        const windows = desk();
        Object.assign(windows[2], { lastActivated: 4000, minimized: true });
        compare(frontTitle(windows, primary), "game");
    }

    function test_a_window_on_two_of_three_desktops_is_in_front_on_the_second() {
        compare(frontTitle(desk({ desktops: ["one", "two"] }), primary, "two"), "game");
        compare(frontTitle(desk({ desktops: ["one", "two"] }), primary, "three"), "");
    }

    function test_a_window_on_another_desktop_is_never_in_front() {
        compare(frontTitle(desk({ desktops: ["two"] }), primary), "browser");
        compare(frontTitle(desk(), primary, "two"), "", "the other desktop has no window");
    }

    function test_a_window_on_every_desktop_is_in_front_on_each() {
        compare(frontTitle(desk({ onAllDesktops: true, desktops: [] }), primary, "two"), "game");
    }

    function test_a_window_never_seen_activated_comes_after_one_that_was() {
        const windows = [window("restored", primary, 0), window("used", primary, 1000)];
        compare(frontTitle(windows, primary), "used");
    }

    function test_a_screen_without_windows_has_none_in_front() {
        verify(Front.windowOn(desk(), { name: "third" }, "one") === null);
    }

    function recentTitles(windows, screen, desktop) {
        return Front.recentOn(windows, screen, desktop ?? "one", 3).map(window => window.title).join(",");
    }

    function test_the_three_windows_used_last_on_a_screen_come_with_the_one_used_last_first() {
        const windows = desk().concat([window("editor", primary, 2500), window("files", primary, 1500)]);
        compare(recentTitles(windows, primary), "game,editor,browser");
        compare(recentTitles(windows, portrait), "chat");
    }

    function test_a_minimised_window_counts_among_the_windows_used_last() {
        compare(recentTitles(desk({ minimized: true }), primary), "game,browser,launcher");
    }

    function test_only_windows_on_the_current_desktop_or_on_every_desktop_count_among_those_used_last() {
        const windows = desk({ desktops: ["two"] });
        windows[0].onAllDesktops = true;
        compare(recentTitles(windows, primary, "one"), "browser,launcher");
        compare(recentTitles(windows, primary, "two"), "game,launcher");
    }

    function test_windows_never_seen_activated_follow_in_stacking_order_the_topmost_first() {
        const lower = window("lower", primary, 0, { stackingOrder: 1 });
        const upper = window("upper", primary, 0, { stackingOrder: 5 });
        const used = window("used", primary, 1000);
        compare(recentTitles([lower, upper, used], primary), "used,upper,lower");
        compare(recentTitles([upper, lower, used], primary), "used,upper,lower", "whatever order the model lists them in");
    }

    function test_windows_never_seen_activated_leave_the_topmost_in_front_whatever_order_the_model_lists_them_in() {
        const lower = window("lower", primary, 0, { stackingOrder: 1 });
        const upper = window("upper", primary, 0, { stackingOrder: 5 });
        compare(frontTitle([lower, upper], primary), "upper");
        compare(frontTitle([upper, lower], primary), "upper");
    }
}
