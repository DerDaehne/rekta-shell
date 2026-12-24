pragma ComponentBehavior: Bound

import QtQuick

// What a short display shows (ReadoutFace), and how a second info follows the first: the same thing only changes its
// value in place; another thing peeks in from below while the one before leaves upwards from where it stands
// (motion.md, "Live tile news"), however fast they come. `info` is { subject, word, icon, level, text, spoken }: what it
// is about, its word, one of Rekta's icons, 0 to 1 or -1 to show the text alone, the text and the words a screen reader
// hears. As wide as the info it shows now.
Item {
    id: leaf

    readonly property alias info: current.info

    // `peeks` is false while nobody sees the info before.
    function show(info: var, peeks: bool) {
        if (info.subject === current.info.subject && peeks) {
            current.info = info;
            return;
        }
        rise.stop();
        if (peeks && Tokens.durationModerate > 0) {
            partingComponent.createObject(leaf, { info: current.info, height: leaf.height, standing: arrival.rising });
            arrival.phase = 0;
            rise.restart();
        } else {
            arrival.phase = 1;
        }
        current.info = info;
    }

    implicitWidth: current.implicitWidth
    implicitHeight: current.implicitHeight

    Peek {
        id: arrival
    }

    NumberAnimation {
        id: rise

        objectName: "rise"
        target: arrival
        property: "phase"
        from: 0
        to: 1
        duration: Tokens.durationModerate
    }

    Face {
        id: current

        objectName: "current"
        anchors.fill: parent
        opacity: arrival.rising
        lift: 1 - arrival.rising
    }

    Component {
        id: partingComponent

        // Leaves from where it stood: `standing` of it had come in.
        Face {
            id: parting

            required property real standing

            objectName: "parting"
            x: (leaf.width - width) / 2
            width: implicitWidth
            opacity: standing * (1 - departure.leaving)
            lift: 1 - standing - departure.leaving
            Accessible.ignored: true

            Peek {
                id: departure

                phase: 0
            }

            NumberAnimation {
                target: departure
                property: "phase"
                running: true
                to: Geometry.peekOutShare
                duration: Geometry.peekOutShare * Tokens.durationModerate

                onFinished: parting.destroy()
            }
        }
    }

    component Face: ReadoutFace {
        id: face

        property var info: ({ subject: "", word: "", icon: "", level: -1, text: "", spoken: "" })
        // How far below its place it stands, as a share of peek-travel; above it below 0.
        property real lift: 0

        icon: info.icon
        level: info.level
        valueText: info.text
        transform: Translate {
            y: Tokens.peekTravel * face.height * face.lift
        }
    }
}
