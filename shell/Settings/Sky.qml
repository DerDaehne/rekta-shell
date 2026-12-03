import QtCore
import QtQml

// The picture of the ground "sky" (shell.md:126–158), from the package of the backgrounds: on the data path, where
// Plasma finds wallpapers too, in KDE's format, which names each picture after its size, so a screen can ask for as
// many pixels as it needs before the picture is read.
QtObject {
    id: sky

    // ponytail: one size of the picture; with more of them in contents/images, pick the nearest per screen as Plasma does.
    property string path: "wallpapers/rekta-sky/contents/images/1920x1080.webp"
    readonly property url url: StandardPaths.locate(StandardPaths.GenericDataLocation, path)
    readonly property bool found: url.toString() !== ""
    readonly property size size: sizeOf(path)
    // The ground is sky.
    property bool chosen: false
    property bool reported: false

    function sizeOf(name: string): size {
        const match = /(\d+)x(\d+)\.\w+$/.exec(name);
        return match ? Qt.size(Number(match[1]), Number(match[2])) : Qt.size(0, 0);
    }

    // Once per run: why a ground of sky stays plain.
    function report(why: string) {
        if (reported)
            return;
        reported = true;
        console.warn(`rekta-shell: the ground sky shows bg alone: ${why}`);
    }

    function reportMissing() {
        if (chosen && !found)
            report(`no ${path} on the data path`);
    }

    onChosenChanged: reportMissing()
    Component.onCompleted: reportMissing()
}
