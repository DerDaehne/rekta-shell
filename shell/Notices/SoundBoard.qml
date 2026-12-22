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

    // A notification's own sound still plays: one at a time, as nobody knows how long a stranger's lasts.
    property bool ownPlays: false
    property var clock: () => Date.now()

    // When the sound each event last made has ended; one of a notification's own counts as long as the figure.
    readonly property var ends: ({})

    readonly property Timer volumeAgain: Timer {
        onTriggered: board.volumeSet()
    }

    // What play-sound.sh is to play, as its arguments; own when they name a sound the notification brings.
    signal run(var sound, bool own)

    // A toast begins. The program's own sound wins, and stands where the figure would in the table.
    function arrived(notification: var) {
        const hints = notification.hints ?? {};
        const event = notification.urgency === NoticeBoard.Critical ? "critical" : "notification";
        const share = shareOf(event);
        if (share === 0 || hints["suppress-sound"])
            return;
        const own = Sound.own(hints, share);
        if (own.length > 0)
            play(event, share, ownPlays ? [] : own);
        else
            play(event, share, [], Sound.kdeEvent(hints));
    }

    function refused() {
        const share = shareOf("refusal");
        if (share > 0)
            play("refusal", share);
    }

    // The person set the volume. The last value sounds too: one that comes while the figure sounds follows it.
    function volumeSet() {
        const share = shareOf("volume");
        const left = leftOf("volume");
        if (share > 0 && left > 0) {
            volumeAgain.interval = left;
            volumeAgain.restart();
            return;
        }
        volumeAgain.stop();
        if (share > 0)
            play("volume", share);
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

    // How long the event's sound still lasts, in ms. More than its length is left only of a clock that was set back.
    function leftOf(event: string): real {
        const left = (ends[event] ?? 0) - clock();
        return left > Sound.lengthOf(Tokens.sound, event) ? 0 : Math.max(0, left);
    }

    // ponytail: an event is not heard again while it still sounds, as two at once would be louder than the family; Rekta
    // does not say yet what a burst sounds like.
    function play(event: string, share: real, own = [], kde = []) {
        if (leftOf(event) > 0)
            return;
        ends[event] = clock() + Sound.lengthOf(Tokens.sound, event);
        const sound = [theme, Sound.figure(event, share)];
        run(kde.length > 0 ? sound.concat("", "", kde) : sound.concat(own), own.length > 0);
    }
}
