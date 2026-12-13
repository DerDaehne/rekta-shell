import QtQml
import Rekta
import Settings

// What the shell the splash fades onto will look like, read from the same files in the same way: theme, ground and
// contrast from the person's settings and the Nix defaults, reduced motion from KDE's animation speed. KSplash has no
// Quickshell to read them with, so the starter hands the paths over as the last three arguments (the Nix defaults,
// settings.json, kdeglobals) and allows XMLHttpRequest to read local files.
QtObject {
    id: prefs

    // The Nix defaults, settings.json and kdeglobals, "" for a file there is none of.
    property var paths: []
    readonly property Layers layers: Layers {
        defaultsText: prefs.read(prefs.paths[0])
        userText: prefs.read(prefs.paths[1])
    }

    // "" for a file that is not there, as the shell's file views give.
    function read(path: string): string {
        if (path === "")
            return "";
        const request = new XMLHttpRequest();
        request.open("GET", "file://" + path.split("/").map(encodeURIComponent).join("/"), false);
        request.send();
        return request.responseText;
    }

    readonly property list<Binding> follow: [
        Binding {
            target: Prefs
            property: "theme"
            value: prefs.layers.theme
        },
        Binding {
            target: Prefs
            property: "ground"
            value: prefs.layers.value("ground")
        },
        Binding {
            target: Prefs
            property: "contrast"
            value: prefs.layers.value("contrast")
        },
        Binding {
            target: Prefs
            property: "systemReducedMotion"
            value: Kdeglobals.animationFactor(prefs.read(prefs.paths[2])) === 0
        }
    ]
}
