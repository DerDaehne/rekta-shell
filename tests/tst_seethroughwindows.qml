pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import DBusCounterpart
import Rekta
import RektaShell.DBus
import "../shell/services"

TestCase {
    id: testCase

    name: "SeeThroughWindows"

    readonly property string effectXml: `
        <interface name="org.rekta.FadeBack">
          <method name="setSeeThrough">
            <arg name="mode" type="s" direction="in"/>
            <arg name="opacity" type="d" direction="in"/>
          </method>
          <method name="version">
            <arg type="s" direction="out"/>
          </method>
          <signal name="loaded"/>
        </interface>`

    // Every setSeeThrough the stand-in was called with, as [mode, opacity].
    property var told: []
    // The settings, bound into the service as shell.qml binds them.
    property string chosen: "none"
    property string step: "slight"

    Counterpart {
        id: bus
    }

    // KWin with its fade-back, as a stand-in on the private bus; without the method while `older` is set.
    Component {
        id: kwinComponent

        DBusConnection {
            property bool older: false

            handler: (path, interfaceName, member, args) => {
                if (member === "version")
                    return "";
                if (member !== "setSeeThrough")
                    return undefined;
                if (older)
                    throw new Error("No such method setSeeThrough");
                testCase.told.push(args);
                return undefined;
            }
        }
    }

    Component {
        id: effectComponent

        FadeBackEffect {
            buildVersion: ""
        }
    }

    Component {
        id: windowsComponent

        SeeThroughWindows {
            chosen: testCase.chosen
            step: testCase.step
        }
    }

    function init() {
        told = [];
        failOnWarning(/FadeBackEffect|TypeError|ReferenceError/);
        tryVerify(() => bus.nameOwner("org.kde.KWin") === "");
    }

    function cleanup() {
        Prefs.theme = "system";
        Prefs.ground = "normal";
        Prefs.contrast = "system";
        Prefs.transparency = "system";
        Prefs.systemColorScheme = Qt.ColorScheme.Light;
    }

    function kwin(): var {
        const standIn = createTemporaryObject(kwinComponent, testCase);
        verify(standIn.own("org.kde.KWin", "/RektaFadeBack", effectXml));
        return standIn;
    }

    // The shell's service and the effect it tells, once the effect has been asked what it has.
    function shell(chosen: string, step: string): var {
        const effect = createTemporaryObject(effectComponent, testCase);
        testCase.chosen = chosen;
        testCase.step = step;
        const windows = createTemporaryObject(windowsComponent, testCase, {
            effect: effect
        });
        roundTrip(effect);
        return windows;
    }

    // The stand-in answers in order, so every earlier call has arrived when this one returns.
    function roundTrip(effect: var) {
        let back = false;
        effect.call("org.kde.KWin", "/RektaFadeBack", "org.rekta.FadeBack", "version", [], "", () => back = true);
        tryVerify(() => back);
    }

    function test_as_the_shell_starts_it_tells_the_effect_the_chosen_windows_and_step_once() {
        kwin();
        shell("inactive", "strong");
        compare(told, [["inactive", 0.82]]);
    }

    function test_nothing_chosen_tells_the_effect_none_at_the_slight_step() {
        kwin();
        shell("none", "slight");
        compare(told, [["none", 0.9]]);
    }

    function test_every_change_of_the_choice_or_the_step_is_told_once_and_nothing_else() {
        kwin();
        const windows = shell("inactive", "slight");
        testCase.chosen = "all";
        roundTrip(windows.effect);
        testCase.step = "strong";
        roundTrip(windows.effect);
        testCase.chosen = "sometimes";
        roundTrip(windows.effect);
        compare(told, [["inactive", 0.9], ["all", 0.9], ["all", 0.82], ["none", 0.82]]);
    }

    function test_under_more_contrast_every_window_is_opaque_and_the_choice_comes_back_as_it_ends() {
        kwin();
        const windows = shell("all", "slight");
        Prefs.contrast = "more";
        roundTrip(windows.effect);
        Prefs.contrast = "normal";
        roundTrip(windows.effect);
        compare(told, [["all", 0.9], ["none", 0.9], ["all", 0.9]]);
    }

    function test_under_less_transparency_every_window_is_opaque_and_the_choice_comes_back_as_it_ends() {
        kwin();
        const windows = shell("inactive", "strong");
        Prefs.transparency = "reduce";
        roundTrip(windows.effect);
        Prefs.transparency = "normal";
        roundTrip(windows.effect);
        compare(told, [["inactive", 0.82], ["none", 0.82], ["inactive", 0.82]]);
    }

    function test_on_the_black_ground_every_window_is_opaque_and_a_light_theme_keeps_the_choice() {
        kwin();
        const windows = shell("inactive", "slight");
        Prefs.ground = "black";
        roundTrip(windows.effect);
        compare(told, [["inactive", 0.9]], "the light theme keeps its own ground");
        Prefs.theme = "dark";
        roundTrip(windows.effect);
        Prefs.ground = "normal";
        roundTrip(windows.effect);
        compare(told, [["inactive", 0.9], ["none", 0.9], ["inactive", 0.9]]);
    }

    function test_an_effect_that_comes_anew_is_told_again() {
        const standIn = kwin();
        const windows = shell("all", "strong");
        standIn.emitSignal("/RektaFadeBack", "org.rekta.FadeBack", "loaded", [], "");
        tryVerify(() => told.length === 2);
        roundTrip(windows.effect);
        compare(told, [["all", 0.82], ["all", 0.82]]);
    }

    function test_an_effect_without_the_method_writes_one_line_however_often_it_is_told() {
        const standIn = kwin();
        standIn.older = true;
        ignoreWarning("FadeBackEffect: setSeeThrough failed: org.freedesktop.DBus.Error.Failed: No such method setSeeThrough");
        const windows = shell("inactive", "slight");
        testCase.chosen = "all";
        roundTrip(windows.effect);
        compare(told, []);
    }
}
