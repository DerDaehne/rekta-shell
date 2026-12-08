import QtQuick
import QtTest
import Quickshell
import DBusCounterpart
import RektaShell.Apps
import Rekta
import "../shell/services"

// The icon of a running window from its app's desktop entry, as Windows looks it up from the AppId Plasma's task manager
// gives: AppEntries over a directory the test writes, Quickshell's icon theme and libtaskmanager as stand-ins.
// Lint reads Quickshell's own types, which lack what the stand-ins add for the test.
// qmllint disable missing-property
TestCase {
    id: testCase

    name: "Windows"

    FileFixture {
        id: files
    }

    Windows {
        id: windows
    }

    // A binding over the icon, as a window's row holds one.
    QtObject {
        id: lateWindow

        readonly property string icon: windows.iconOf("org.example.Late")
    }

    function app(name: string, more: var): string {
        return ["[Desktop Entry]", "Type=Application", `Name=${name}`, ...more, ""].join("\n");
    }

    // Konsole, whose icon the theme has; Steam's game, known by the class of its windows; an app without a class.
    function initTestCase() {
        files.write("apps/org.kde.konsole.desktop", app("Konsole", ["Icon=utilities-terminal"]));
        files.write("apps/steam_app_730.desktop", app("Counter-Strike 2", ["Icon=steam_icon_730", "StartupWMClass=cs2"]));
        files.write("apps/org.example.Plain.desktop", app("Plain", ["Icon=plain"]));
        Quickshell.themeIcons = ["utilities-terminal", "steam_icon_730", "plain", "late"];
        const scans = AppEntries.scans;
        AppEntries.dirs = [files.path("apps")];
        tryVerify(() => AppEntries.scans >= scans + 2, 5000);
    }

    function test_a_window_shows_the_icon_of_the_entry_its_app_id_names() {
        compare(windows.iconOf("org.kde.konsole"), "image://icon/utilities-terminal");
    }

    function test_a_window_whose_app_id_is_its_class_shows_the_icon_of_the_entry_with_that_startup_class() {
        compare(windows.iconOf("cs2"), "image://icon/steam_icon_730");
    }

    function test_a_window_without_an_app_id_or_with_an_unknown_one_shows_no_icon() {
        compare(windows.iconOf(""), "", "though an entry has no class");
        compare(windows.iconOf("org.example.Unknown"), "");
    }

    function test_a_window_shows_its_icon_once_its_app_is_installed() {
        compare(lateWindow.icon, "");
        files.write("apps/org.example.Late.desktop", app("Late", ["Icon=late"]));
        tryCompare(lateWindow, "icon", "image://icon/late", 5000);
    }

    // The screen the windows below stand on, as a ShellScreen gives its place.
    readonly property var screen: ({ x: 1600, y: 0 })

    // Windows as the task model lists them: on this screen and desktop unless said otherwise, the order of the rows
    // being no order of use. A list role holds a string here, as ListModel would turn a list into a model of its own;
    // the desktop is found in it all the same.
    function listWindows(): var {
        const tasks = findChild(windows, "tasks");
        findChild(windows, "desktops").currentDesktop = "one";
        const here = Qt.rect(screen.x, screen.y, 1600, 900);
        const row = (title, more) => Object.assign({ IsWindow: true, IsActive: false, IsMinimized: false, IsOnAllVirtualDesktops: false,
            VirtualDesktops: "one", ScreenGeometry: here, LastActivated: new Date(0), StackingOrder: 0, display: title }, more);
        tasks.clear();
        tasks.append(row("older", { LastActivated: new Date(2000) }));
        tasks.append(row("other screen", { LastActivated: new Date(9000), StackingOrder: 2, ScreenGeometry: Qt.rect(screen.x + 1600, screen.y, 800, 600) }));
        tasks.append(row("front", { LastActivated: new Date(5000) }));
        tasks.append(row("other desktop", { LastActivated: new Date(9000), VirtualDesktops: "two" }));
        tasks.append(row("minimised", { IsMinimized: true, LastActivated: new Date(6000) }));
        tasks.append(row("on all desktops", { IsOnAllVirtualDesktops: true, VirtualDesktops: "", LastActivated: new Date(1000) }));
        tasks.append(row("launching", { IsWindow: false, LastActivated: new Date(9000) }));
        tryCompare(windows.all, "length", 6);
        return tasks;
    }

    function titles(list: var): string {
        return Array.from(list).map(window => window.title).join(", ");
    }

    function test_the_windows_used_last_on_a_screen_are_those_of_its_current_desktop_as_many_as_asked() {
        listWindows();
        compare(titles(windows.recentOn(screen, Geometry.appBarRecentRuns)), "minimised, front, older", "the bar asks for at most three");
        compare(titles(windows.recentOn(screen, 4)), "minimised, front, older, on all desktops");
        compare(titles(windows.recentOn(screen, 1)), "minimised");
    }

    function test_every_window_is_listed_once_the_one_used_last_first_and_never_launch_notices() {
        listWindows();
        compare(titles(windows.all), "other screen, other desktop, minimised, front, older, on all desktops");
    }

    // The task model keeps its rows where they are and announces only that a window became active, not its new time.
    function test_a_window_that_becomes_active_comes_first_and_in_front() {
        const tasks = listWindows();
        tasks.setProperty(0, "IsActive", true);
        compare(titles(windows.all), "older, other screen, other desktop, minimised, front, on all desktops");
        compare(windows.frontOn(screen)?.title, "older");
    }

    function test_the_window_in_front_on_a_screen_is_the_one_used_last_there_that_is_not_minimised() {
        listWindows();
        compare(windows.frontOn(screen)?.title, "front");
    }

    function test_toggling_a_window_minimised_asks_the_task_model_for_its_own_row_and_activating_does_not() {
        const tasks = listWindows();
        tasks.toggled = [];
        tasks.activated = [];
        const front = windows.frontOn(screen);
        front.toggleMinimized();
        compare(tasks.toggled, [front.index]);
        compare(tasks.activated, []);
        front.activate();
        compare(tasks.activated, [front.index]);
    }
}
