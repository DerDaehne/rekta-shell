import QtQml
import RektaShell.Picture

// The person's own picture as the ground (shell.md:126–156): its file read only as far as its header, off the GUI
// thread, so a screen reads the picture no larger than it needs. Why a ground of it stays plain is logged once per run,
// without its path, which is the person's.
QtObject {
    id: own

    // The ground is the own picture.
    property bool chosen: false
    property string path
    readonly property PictureFile file: PictureFile {
        path: own.chosen ? own.path : ""
    }
    // What the ground shows: the file until its header says it holds no picture; nothing while it is not chosen.
    readonly property url url: chosen && path !== "" && file.status !== PictureFile.Missing && file.status !== PictureFile.Unreadable ? file.url : ""
    readonly property size size: file.size
    readonly property bool turned: file.turned
    readonly property int status: file.status
    property bool reported: false

    // Once per run: why a ground of the own picture stays plain.
    function report(why: string) {
        if (reported)
            return;
        reported = true;
        console.warn(`rekta-shell: the ground picture shows bg alone: ${why}`);
    }

    function reportFault() {
        if (!chosen)
            return;
        if (path === "")
            report("no picture is set");
        else if (status === PictureFile.Missing)
            report("its file is missing");
        else if (status === PictureFile.Unreadable)
            report("its file holds no picture Qt can read");
    }

    // Once the event loop runs: while the shell starts, `chosen` can arrive before its path.
    onChosenChanged: Qt.callLater(reportFault)
    onStatusChanged: Qt.callLater(reportFault)
    Component.onCompleted: Qt.callLater(reportFault)
}
