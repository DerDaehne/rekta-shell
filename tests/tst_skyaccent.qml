import QtQuick
import QtTest
import Rekta
import Settings

TestCase {
    name: "SkyAccent"

    // colour.md:354–359: the accent and the text on it per set of light, dark and more contrast.
    readonly property var rose: ({
            light: ["#714d4b", "#faf8f4"],
            dark: ["#bb9390", "#1b1916"],
            lightContrast: ["#6f4c4a", "#faf8f4"],
            darkContrast: ["#efc5c2", "#1b1916"]
        })
    readonly property var himmel: ({
            light: ["#7b8892", "#1f1a14"],
            dark: ["#97a5af", "#1b1916"],
            lightContrast: ["#49565f", "#faf8f4"],
            darkContrast: ["#99a7b1", "#1b1916"]
        })
    // Every colour set with the set whose pair it takes: the black ground and dusk take the theme's below (colour.md:348–349).
    readonly property var below: ({
            light: "light",
            dark: "dark",
            lightContrast: "lightContrast",
            darkContrast: "darkContrast",
            black: "dark",
            blackContrast: "darkContrast",
            duskLight: "light",
            duskDark: "dark",
            duskLightContrast: "lightContrast",
            duskDarkContrast: "darkContrast",
            duskBlack: "dark",
            duskBlackContrast: "darkContrast"
        })

    // The settings as the shell reads them.
    Layers {
        id: settings
    }

    function init() {
        Prefs.accent = Qt.binding(() => settings.accent);
    }

    function cleanup() {
        settings.userText = "";
        settings.defaultsText = "";
        Prefs.theme = "system";
        Prefs.contrast = "system";
        Prefs.ground = "normal";
    }

    function setTo(text: string) {
        settings.userText = `{"version":1,${text}}`;
    }

    function hasPair(set: string, accent: string, onAccent: string): bool {
        const colours = Tokens[set];
        return Qt.colorEqual(colours.accent, accent) && Qt.colorEqual(colours.textOnAccent, onAccent) && Qt.colorEqual(colours.focus, accent);
    }

    // Each set's accent, the text on it and the focus ring are the pair the table gives for the set below.
    function verifyEverySetTakes(table: var) {
        for (const set of Object.keys(below)) {
            const [accent, onAccent] = table[below[set]];
            verify(hasPair(set, accent, onAccent), `${set}: ${Tokens[set].accent} on ${Tokens[set].textOnAccent}, ring ${Tokens[set].focus}; wanted ${accent} on ${onAccent}`);
        }
    }

    function verifyEverySetKeepsInk(why: string) {
        for (const set of Object.keys(below)) {
            const ink = Tokens.accents.ink[set];
            verify(hasPair(set, ink.accent, ink.textOnAccent), `${why}, ${set}: ${Tokens[set].accent} on ${Tokens[set].textOnAccent}, ring ${Tokens[set].focus}`);
        }
    }

    function test_with_the_ground_sky_and_no_choice_every_colour_set_takes_rose_and_the_black_ground_and_dusk_the_pair_below() {
        setTo('"background":"sky"');
        compare(Prefs.accent, "rose");
        verifyEverySetTakes(rose);
    }

    function test_himmel_chosen_for_sky_gives_every_colour_set_its_pair() {
        setTo('"background":"sky","skyAccent":"himmel"');
        verifyEverySetTakes(himmel);
    }

    function test_rose_chosen_for_sky_is_rose() {
        settings.defaultsText = '{"skyAccent":"himmel"}';
        setTo('"background":"sky","skyAccent":"rose"');
        verifyEverySetTakes(rose);
    }

    function test_the_nix_defaults_bring_sky_and_himmel_without_a_settings_file() {
        settings.defaultsText = '{"background":"sky","skyAccent":"himmel"}';
        compare(Prefs.accent, "himmel");
        verifyEverySetTakes(himmel);
    }

    function test_every_other_ground_keeps_ink_whatever_accent_is_chosen_for_sky() {
        verifyEverySetKeepsInk("no settings: solid");
        for (const ground of ["solid", "rekta", "something else"]) {
            setTo(`"background":"${ground}","skyAccent":"himmel"`);
            verifyEverySetKeepsInk(ground);
        }
    }

    function test_an_accent_sky_does_not_bring_is_its_default_rose() {
        for (const name of ["teal", "ink", "constructor", "__proto__", ""]) {
            setTo(`"background":"sky","skyAccent":"${name}"`);
            compare(Prefs.accent, "rose", name);
        }
        verifyEverySetTakes(rose);
    }

    function test_an_accent_name_tokens_do_not_hold_leaves_ink() {
        for (const name of ["__proto__", "constructor", "hasOwnProperty", "teal"]) {
            Prefs.accent = name;
            compare(Tokens.accentPairs, null, name);
            verifyEverySetKeepsInk(name);
        }
    }

    function test_a_change_of_ground_or_accent_takes_effect_at_once_in_the_colours_in_use() {
        Prefs.theme = "dark";
        verify(hasPair("color", Tokens.accents.ink.dark.accent, Tokens.accents.ink.dark.textOnAccent), "solid: ink");
        setTo('"background":"sky"');
        verify(hasPair("color", ...rose.dark), "sky: rose");
        setTo('"background":"sky","skyAccent":"himmel"');
        verify(hasPair("color", ...himmel.dark), "himmel");
        Prefs.contrast = "more";
        verify(hasPair("color", ...himmel.darkContrast), "himmel with more contrast");
        Prefs.ground = "black";
        verify(hasPair("color", ...himmel.darkContrast), "himmel on the black ground with more contrast");
        setTo('"background":"rekta","skyAccent":"himmel"');
        verify(hasPair("color", Tokens.accents.ink.blackContrast.accent, Tokens.accents.ink.blackContrast.textOnAccent), "the echo: ink");
    }
}
