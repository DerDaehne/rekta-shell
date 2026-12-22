import QtQuick
import Quickshell
import Quickshell.Io
import Notices

// Plays what the board decides, each sound in a process of its own through libcanberra: nothing is loaded and no stream
// is open while the shell is silent, the shell never waits for the audio server, and without one the process ends.
Scope {
    id: sounds

    property alias on: soundBoard.on
    property alias musicPlays: soundBoard.musicPlays
    property alias inCall: soundBoard.inCall
    property alias doNotDisturb: soundBoard.doNotDisturb
    property alias fullScreen: soundBoard.fullScreen
    readonly property SoundBoard board: soundBoard

    SoundBoard {
        id: soundBoard

        locked: lockState.locked
        ownPlays: ownSound.running
        onRun: (sound, own) => {
            const command = ["/bin/sh", Quickshell.shellPath("Notices/play-sound.sh")].concat(sound);
            if (own)
                ownSound.exec(command);
            else
                Quickshell.execDetached(command);
        }
    }

    Process {
        id: ownSound
    }

    LockState {
        id: lockState
    }

    FileView {
        path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/kdeglobals`
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onLoaded: sounds.read(text())
        onLoadFailed: sounds.read("")
    }

    function read(kdeglobals: string) {
        soundBoard.theme = Sound.theme(kdeglobals);
        soundBoard.allowed = Sound.enabled(kdeglobals);
    }
}
