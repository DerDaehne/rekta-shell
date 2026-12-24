import QtQuick
import Rekta

// What one monitor shows while the session is locked, on the plain ground, everything a space-xl from the edges: the
// time in the display step top left with the date as its fact line, bottom left the name as the screen's one bold title
// over the password field and the row of "entsperren" and "benutzer wechseln", bottom right the status area. Only the active monitor
// shows it all; the others show the clock alone, as an inactive title, and the rest comes and goes as a state change
// (motion.md).
Rectangle {
    id: face

    // The monitor the user is at.
    property bool active: true
    property date now: new Date()
    property var locale: Qt.locale()
    property string userName
    // What was typed is being checked; field and button take nothing meanwhile.
    property bool checking: false
    property string error
    // PAM's own information, said at the field unless Caps Lock is on.
    property string info
    property bool capsLock: false
    // The keyboard layouts' short names; the choice shows only when there are several.
    property list<string> layouts
    property int layoutIndex: 0
    property bool canSwitchUser: true
    // What is playing; no title, nothing is.
    property string playingTitle
    property string playingArtist
    // How many notifications wait unseen in the shell.
    property int unseen: 0

    signal submitted(string secret)
    signal layoutChosen(int index)
    signal switchUser

    color: Tokens.color.bg

    // After a check the input stays, all of it selected, so typing replaces it (forms.md, "When the server says no").
    // The field turns editable first: a TextInput drops its selection whenever readOnly changes.
    onCheckingChanged: {
        field.readOnly = checking;
        if (checking)
            return;
        field.selectAll();
        if (active && error !== "")
            field.refuse();
    }
    onActiveChanged: {
        if (active)
            field.selectAll();
    }
    Component.onCompleted: {
        field.readOnly = checking;
        if (active)
            field.selectAll();
    }

    // The clock wakes once a minute, when the minute changes; a new interval restarts it.
    Timer {
        objectName: "tick"
        interval: Calendar.untilNextMinute(face.now)
        running: true
        repeat: true
        onTriggered: face.now = new Date()
    }

    LockClock {
        id: clock

        objectName: "clock"
        x: Tokens.spaceXl
        y: Tokens.spaceXl
        active: face.active
        text: Calendar.timeWords(face.now, face.locale)
    }

    Item {
        objectName: "rest"
        anchors.fill: parent
        opacity: face.active ? 1 : 0
        enabled: face.active

        Behavior on opacity {
            NumberAnimation {
                duration: Tokens.durationShort
                easing.type: Easing.Bezier
                easing.bezierCurve: Tokens.easeBase
            }
        }

        Facts {
            objectName: "date"
            x: Tokens.spaceXl
            y: clock.y + clock.height
            text: Calendar.longDateWords(face.now, face.locale)
            font.features: Typeface.tabular
            color: dateRoll.running ? "transparent" : dateRoll.ink
            Accessible.role: Accessible.StaticText
            Accessible.name: text
            Accessible.ignored: !face.active

            Roll {
                id: dateRoll

                ink: Tokens.color.textContrastHigh
                seen: face.active
            }
        }

        Column {
            id: signIn

            objectName: "signIn"
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.spaceXl
            spacing: Tokens.spaceS

            Title {
                objectName: "name"
                text: face.userName
                Accessible.role: Accessible.StaticText
                Accessible.name: text
                Accessible.ignored: !face.active
            }

            // The layouts stand beside the field, level with its input (forms.md: segments for two to five options).
            Item {
                width: field.width + (face.layouts.length > 1 ? Tokens.spaceM + layoutChoice.width : 0)
                height: field.height

                Field {
                    id: field

                    objectName: "password"
                    width: 2 * Tokens.tileUnit + Tokens.spaceS
                    label: "passwort"
                    echoMode: TextInput.Password
                    error: face.error
                    hint: face.capsLock ? "Die Feststelltaste ist an." : face.info
                    onAccepted: face.submitted(field.text)
                }

                Segments {
                    id: layoutChoice

                    objectName: "layouts"
                    x: field.width + Tokens.spaceM
                    y: field.inputY
                    visible: face.layouts.length > 1
                    options: face.layouts
                    currentIndex: face.layoutIndex
                    onActivated: index => face.layoutChosen(index)
                }
            }

            // The dots keep their room while they rest, so field and button never move (states.md, "Loading": what
            // was there stays); they are as wide as the field (data.md, "Progress").
            Dots {
                objectName: "dots"
                width: field.width
                running: face.checking
                text: "wird geprüft …"
            }

            Row {
                spacing: Tokens.spaceS

                Button {
                    objectName: "unlock"
                    variant: "primary"
                    text: "entsperren"
                    onClicked: face.submitted(field.text)
                }

                Button {
                    objectName: "switchUser"
                    visible: face.canSwitchUser
                    variant: "quiet"
                    text: "benutzer wechseln"
                    onClicked: face.switchUser()
                }
            }
        }

        Column {
            objectName: "corner"
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.spaceXl

            // What is going on as figures and words, right-aligned, new messages before what is playing
            // (site/index.html:793); it takes no room while it holds nothing. Unsized, the figures stand in one row.
            Figures {
                objectName: "status"
                x: parent.width - width
                visible: face.unseen > 0 || face.playingTitle !== ""

                Stat {
                    id: notices

                    objectName: "notices"
                    visible: face.unseen > 0
                    value: `${face.unseen}`
                    label: face.unseen === 1 ? "neue meldung" : "neue meldungen"
                    icon: "bell"
                }

                Stat {
                    id: playing

                    objectName: "playing"
                    visible: face.playingTitle !== ""
                    value: face.playingTitle
                    label: face.playingArtist !== "" ? `läuft · ${face.playingArtist}` : "läuft"
                    icon: "music"
                    // ponytail: Rekta does not say how a long title is held as a figure's value; it ends on one
                    // line in an ellipsis, at the room beside the sign-in, as far from it as the showcase's status
                    // from its account (space-l, site/site.css:232). Follow Rekta's answer once it has one.
                    maximumWidth: face.width - 2 * Tokens.spaceXl - signIn.width - Tokens.spaceL
                        - (face.unseen > 0 ? notices.width + Tokens.spaceM : 0)
                }
            }
        }
    }

    InputWatch {}
}
