import QtQuick
import Rekta

// When the shell sounds, and what: Rekta's figure of each event, or a notification's own sound in its place, by Rekta's
// table of silence (docs/sound.md). It hands out commands and plays nothing itself.
QtObject {
    id: board

    // The setting "klänge".
    property bool on: true
    // The [Sounds] of Plasma's kdeglobals.
    property bool allowed: true
    property string theme: "rekta"

    // The situations of the table.
    property bool musicPlays: false
    property bool inCall: false
    property bool doNotDisturb: false
    property bool fullScreen: false
    property bool locked: false

    // The script that runs a figure only where the KDE program of a notification does not play a sound itself.
    property string unlessKdePlays: ""
    property var clock: () => Date.now()

    // When each event's figure last played has ended.
    readonly property var ends: ({})

    readonly property Timer volumeAgain: Timer {
        onTriggered: board.volumeSet()
    }

    signal run(var command)

    // A toast begins. The program's own sound wins, and stands where the figure would in the table.
    function arrived(notification: var) {
        const hints = notification.hints ?? {};
        const event = notification.urgency === NoticeBoard.Critical ? "critical" : "notification";
        const share = shareOf(event);
        if (share === 0 || hints["suppress-sound"])
            return;
        const own = Sound.own(hints, share, theme);
        if (own.length > 0) {
            run(own);
            return;
        }
        const kde = Sound.kdeEvent(hints);
        playFigure(event, share, kde.length > 0 ? ["/bin/sh", unlessKdePlays].concat(kde) : []);
    }

    function refused() {
        const share = shareOf("refusal");
        if (share > 0)
            playFigure("refusal", share, []);
    }

    // The person set the volume. The last value sounds too: one that comes while the figure sounds follows it.
    function volumeSet() {
        const share = shareOf("volume");
        const left = (ends.volume ?? 0) - clock();
        if (share > 0 && left > 0) {
            volumeAgain.interval = left;
            volumeAgain.restart();
            return;
        }
        volumeAgain.stop();
        if (share > 0)
            playFigure("volume", share, []);
    }

    function shareOf(event: string): real {
        if (!on || !allowed)
            return 0;
        return Sound.factor(Tokens.sound.silence[event], {
            "music": musicPlays,
            "call": inCall,
            "do-not-disturb": doNotDisturb,
            "full-screen": fullScreen,
            "locked": locked
        });
    }

    // ponytail: a figure that still sounds is not begun again, as two at once would be louder than the family; Rekta does
    // not say yet what a burst sounds like.
    function playFigure(event: string, share: real, before: var) {
        const now = clock();
        if (now < (ends[event] ?? 0))
            return;
        ends[event] = now + Sound.lengthOf(Tokens.sound, event);
        run(before.concat(Sound.figure(event, share, theme)));
    }
}
