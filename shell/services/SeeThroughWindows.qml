import QtQml
import Rekta

// Other programs' windows seen through as the person chose, told to KWin's rekta-fadeback, which draws them: as the
// shell starts, on every change of the choice or of the glass, and as the effect comes anew; never in between.
QtObject {
    id: windows

    required property FadeBackEffect effect
    // As the settings have them: none, inactive or all; slight or strong.
    required property string chosen
    required property string step

    readonly property string mode: SeeThrough.modeOf(chosen)
    readonly property real opacity: SeeThrough.stepOpacity(step)

    readonly property Connections effectComes: Connections {
        target: windows.effect

        function onReceived() {
            windows.tell();
        }
    }

    function tell() {
        effect.tell("setSeeThrough", [mode, opacity], "sd");
    }

    // Once for whatever changes together; both take their first values as the service is made, so it tells as the
    // shell starts too.
    onModeChanged: Qt.callLater(tell)
    onOpacityChanged: Qt.callLater(tell)
}
