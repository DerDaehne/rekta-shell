import QtQuick
import QtTest
import Rekta
import "../splash/contents/splash"

// The rekta splash as KSplash runs it, one window per screen: the ground, the word and the large busy line.
TestCase {
    id: testCase

    name: "Splash"
    visible: true
    when: windowShown
    width: 1600
    height: 900

    readonly property string fixtures: Qt.resolvedUrl("splash").toString().replace("file://", "")
    readonly property var givenFiles: [`${fixtures}/defaults.json`, `${fixtures}/settings.json`, `${fixtures}/kdeglobals`]
    readonly property var noFiles: ["", `${fixtures}/there-is-none.json`, `${fixtures}/there-is-none`]

    Component {
        id: splashComponent

        Splash {
            width: 1600
            height: 900
        }
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Binding loop|QML Splash/);
    }

    function test_the_splash_stands_on_the_ground_the_shell_stands_on() {
        const splash = createTemporaryObject(splashComponent, testCase, { settingsFiles: noFiles });
        compare(splash.color, Tokens.color.bg);
    }

    function test_the_word_stands_above_a_line_across_the_middle_of_the_window_space_l_clear_of_it() {
        const splash = createTemporaryObject(splashComponent, testCase, { settingsFiles: noFiles });
        const line = findChild(splash, "busySegment").parent;
        const word = findChild(line, "word");
        compare(line.Accessible.role, Accessible.ProgressBar);
        compare(line.Accessible.name, "rekta");
        compare(word.text, "rekta");
        compare(line.width, 1600);
        compare(line.mapToItem(splash, 0, 0).y, (900 - Tokens.spaceS) / 2);
        compare(findChild(line, "busySegment").width, Tokens.busyLargeTrack * 1600);
        compare(word.mapToItem(splash, 0, word.height).y, line.mapToItem(splash, 0, 0).y - Tokens.spaceL);
        compare(word.font.weight, Tokens.fontWeightLight);
    }

    function test_the_line_and_the_word_stand_in_every_stage_until_ksplash_closes_the_window() {
        const splash = createTemporaryObject(splashComponent, testCase, { settingsFiles: noFiles });
        const line = findChild(splash, "busySegment").parent;
        for (let stage = 0; stage <= 6; stage++) {
            splash.stage = stage;
            verify(line.visible, `the line stands in stage ${stage}`);
            verify(findChild(line, "word").visible, `the word stands in stage ${stage}`);
        }
    }

    function test_the_settings_files_give_the_ground_the_theme_the_contrast_and_the_motion_as_the_shell_reads_them() {
        const splash = createTemporaryObject(splashComponent, testCase, { settingsFiles: givenFiles });
        compare(Prefs.ground, "black", "the Nix defaults give the ground");
        compare(Prefs.contrast, "normal", "the person's settings win over the Nix defaults");
        compare(Prefs.theme, "dusk");
        compare(Prefs.systemReducedMotion, true, "an animation speed of 0 reduces motion");
        compare(splash.color, Tokens.color.bg);
        verify(Tokens.dusk, "the colours are dusk's");
        compare(findChild(splash, "busySegment").ink, Tokens.color.textContrastMedium, "the line stands whole");
    }

    function test_the_splash_reads_the_three_files_the_starter_appends_after_the_package() {
        const splash = createTemporaryObject(splashComponent, testCase, { settingsFiles: noFiles });
        compare(splash.settingsFilesOf(["ksplashqml", "/package", "/defaults.json", "/settings.json", "/kdeglobals"]),
            ["/defaults.json", "/settings.json", "/kdeglobals"]);
    }

    function test_a_path_with_a_space_a_percent_and_a_hash_is_read_as_it_is_written() {
        createTemporaryObject(splashComponent, testCase, { settingsFiles: ["", `${fixtures}/odd dir %41#x/settings.json`, ""] });
        compare(Prefs.ground, "black");
    }

    function test_without_files_the_splash_keeps_the_shells_defaults_and_moves() {
        const splash = createTemporaryObject(splashComponent, testCase, { settingsFiles: noFiles });
        compare(Prefs.ground, "normal");
        compare(Prefs.contrast, "system");
        compare(Prefs.theme, "system");
        compare(Prefs.systemReducedMotion, false);
        compare(findChild(splash, "busySegment").ink, Tokens.color.textPrimary);
    }
}
