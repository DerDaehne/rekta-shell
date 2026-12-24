import QtQuick
import Rekta

// An entry of the clipboard history as a row of the palette: its first line over "program · time", and two quiet icon
// buttons at its end, "anheften" and "entfernen". The row the keys are on looks focused while the focus stays in the
// field (rekta.css:1246), a press sinks it (rekta.css:421).
// A deviation from Rekta, whose palette row is one label and a key: the second line and the buttons.
Item {
    id: row

    property string words
    property string program
    // Its time and lines, which stay whole while a long program name gives way.
    property string detail
    property string spoken
    property bool active: false
    property bool pinned: false
    // Why it cannot be pinned, such as the limit of pinned ones.
    property string pinBlocked: ""

    // The pointer is over it, at `at` in the window; Qt says so too when the row comes to lie under a still one.
    signal pointed(point at)
    signal chosen
    signal pinAsked
    signal removeAsked
    // At `at` in the row.
    signal menuAsked(point at)

    Accessible.role: Accessible.ListItem
    Accessible.name: spoken
    Accessible.selected: active
    Accessible.onPressAction: chosen()

    Press {
        id: press
    }

    MouseArea {
        id: area

        // Told by the press: a hold does not say it.
        property bool touch: false

        objectName: "area"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        pressAndHoldInterval: Tokens.durationLongPress

        // The buttons take a left press themselves; the row's menu opens over them too.
        onPressed: mouse => {
            touch = mouse.source !== Qt.MouseEventNotSynthesized;
            if (mouse.button === Qt.RightButton)
                row.menuAsked(Qt.point(mouse.x, mouse.y));
            else if (mouse.x >= controls.x)
                mouse.accepted = false;
            else
                press.start(0, 0);
        }
        onPositionChanged: mouse => row.pointed(mapToItem(null, mouse.x, mouse.y))
        onReleased: press.release(!touch)
        onCanceled: press.release(true)
        // The menu is a finger's or a pen's way; a mouse has its right button, and a slow click stays a click.
        onPressAndHold: mouse => {
            if (!touch) {
                mouse.accepted = false;
                return;
            }
            press.release(true);
            row.menuAsked(Qt.point(mouse.x, mouse.y));
        }
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                row.chosen();
        }
    }

    Item {
        objectName: "face"
        anchors.fill: parent
        scale: press.rowScale

        Tint {
            lit: row.active || press.held
        }

        Body {
            id: heading

            objectName: "words"
            x: Tokens.spaceM
            y: (row.height - height - meta.height) / 2
            width: controls.x - Tokens.spaceM - x
            text: row.words
            lineHeightFactor: Tokens.lineHeightCompact
            wrapMode: Text.NoWrap
            maximumLineCount: 1
            elide: Text.ElideRight
            Accessible.ignored: true
        }

        Meta {
            id: source

            objectName: "program"
            x: heading.x
            y: meta.y
            width: Math.min(implicitWidth, heading.width - meta.width)
            text: row.program
            wrapMode: Text.NoWrap
            maximumLineCount: 1
            elide: Text.ElideRight
            Accessible.ignored: true
        }

        Meta {
            id: meta

            objectName: "detail"
            x: source.x + source.width
            y: heading.y + heading.height
            width: Math.min(implicitWidth, heading.width)
            text: row.program !== "" ? ` · ${row.detail}` : row.detail
            wrapMode: Text.NoWrap
            maximumLineCount: 1
            elide: Text.ElideRight
            Accessible.ignored: true
        }

        FocusRing {
            objectName: "ring"
            shown: row.active
            entry: true
            offset: -Geometry.focusRingInsetInRow
        }
    }

    Row {
        id: controls

        anchors.right: parent.right
        anchors.rightMargin: Tokens.spaceS
        anchors.verticalCenter: parent.verticalCenter

        IconButton {
            objectName: "pin"
            variant: "quiet"
            inRow: true
            icon: "pin"
            label: row.pinned ? "lösen" : row.pinBlocked !== "" ? `anheften (${row.pinBlocked})` : "anheften"
            disabledReason: row.pinned ? "" : row.pinBlocked
            onClicked: row.pinAsked()
        }

        IconButton {
            objectName: "remove"
            variant: "quiet"
            inRow: true
            icon: "close"
            label: "entfernen"
            onClicked: row.removeAsked()
        }
    }
}
