import QtQml

// Hands the display of one screen what the readout says while it speaks on that screen: on the one it names, else on the
// primary one. An info elsewhere takes the place of the one standing here, so a display that loses it leaves.
QtObject {
    id: feed

    required property KeyReadout readout
    // A display: info, press(), say(words) and leave().
    required property var display
    // The screen of the display, and the primary one.
    required property var screen
    required property var primaryScreen
    readonly property bool here: (readout.screen ?? primaryScreen) === screen

    onHereChanged: {
        if (!here)
            display.leave();
    }

    readonly property Binding content: Binding {
        when: feed.here
        target: feed.display
        property: "info"
        value: feed.readout.view
        restoreMode: Binding.RestoreNone
    }

    readonly property Connections words: Connections {
        target: feed.here ? feed.readout : null

        function onPressed() {
            feed.display.press();
        }

        function onNews(words: string) {
            feed.display.say(words);
        }
    }
}
