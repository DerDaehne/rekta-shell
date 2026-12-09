pragma ComponentBehavior: Bound

import QtQuick
import Rekta

// One notification in the centre, a row on a hairline (rekta.css:81–83): the picture or the app's icon, square with a
// tile's corners, the summary in semibold, the sender's name and how long ago ("Kalender · 3 min", the name left out
// when none is known) and a quiet "entfernen" button at the end, one line of the body, cut, and under it up to two of
// the notification's actions as quiet buttons. A job another program runs has its status and progress between the
// two. A click, Enter or Space presses the row, tinted on hover and press like a toast's text. A removable row always
// has the button; Delete, or pulling it towards the trailing edge, are shortcuts to it (collections.md:236–238). Let go
// past half its width the pulled row leaves, else it glides back. Leaving, it fades and drifts as a row that leaves a
// list does, a pulled row on to its full width (motion.md, "Arriving, leaving"); then it has gone.
Item {
    id: row

    required property int index
    required property int order
    // The name of the program that sent it, empty for none.
    required property string app
    required property string summary
    required property string body
    required property string icon
    // When it arrived, in ms, and the time it is told against; the words follow `now`.
    required property double stamp
    // JSON: [{ identifier, text }], the actions beside the default one.
    required property string actions
    property var now: new Date()
    property var locale: Qt.locale()
    // A job (live.md:125–127): its status, empty for a notification, the word for it, and while it runs its progress, 0 to
    // 1 or below 0 while the share is unknown.
    property string status
    property string statusWord
    property real progress: -1
    property bool progressShown: false
    // False where the row is only a view of the centre's: no button and no pull.
    property bool removable: true
    // What the row stands on, which the picture's corners are drawn in (Picture.ground).
    property color ground: Tokens.color.bg
    readonly property string time: Calendar.ago(new Date(stamp), now, locale)
    readonly property var actionList: JSON.parse(actions)
    // The most verbs it offers (the board gives at most two).
    readonly property int verbSlots: 2
    // The focus is in it, also on a button of its own.
    readonly property bool holdsFocus: focusIn(row)
    // How far the pointer has pulled it towards the trailing edge.
    property real pulled: 0
    // Runs from 0 to 1 as it leaves.
    property real leaving: 0
    readonly property bool going: leaving > 0 || goingOut.running
    // Pulled past half its width: let go, it leaves the rest of its width (rekta.js:3699–3702).
    readonly property bool pulledAway: pulled > Geometry.rowPullAway * width
    readonly property real leaveDistance: pulledAway ? width - pulled : Geometry.rowLeaveDrift

    signal pressed
    signal actionPressed(string identifier)
    // Delete was pressed on it, or it was pulled away: it should leave.
    signal removing
    // It has left.
    signal gone

    function focusIn(part: Item): bool {
        let item = Window.window?.activeFocusItem;
        while (item && item !== part)
            item = item.parent;
        return item === part;
    }

    // Its verbs have ended, as a job's do: a focus that was on one of them goes to the row, which Qt would leave on the hidden button. The list is read from the text, as actionList has not followed yet.
    onActionsChanged: {
        if (JSON.parse(actions).length === 0 && focusIn(offers))
            row.forceActiveFocus();
    }

    // A tap on one of its verbs is that button's, not the row's.
    function overVerbs(point: point): bool {
        return offers.visible && offers.contains(row.mapToItem(offers, point));
    }

    function leave() {
        if (going)
            return;
        glidingBack.stop();
        goingOut.start();
    }

    function letGo() {
        if (pulledAway)
            removing();
        else
            glidingBack.start();
    }

    width: parent ? parent.width : 0
    implicitHeight: Geometry.hairline + 2 * Tokens.spaceS + heading.height + (detail.visible ? detail.height : 0) + (stateLine.visible ? stateLine.height : 0) + (offers.visible ? offers.height : 0)
    activeFocusOnTab: !going
    Accessible.role: Accessible.Button
    Accessible.name: [app, summary, body, statusWord, time].filter(part => part !== "").join(", ")
    Accessible.onPressAction: pressed()

    Keys.onPressed: event => {
        if (KeyLayers.removesEntry(event)) {
            removing();
        } else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            // A held key presses once.
            if (!event.isAutoRepeat)
                pressed();
        } else {
            return;
        }
        event.accepted = true;
    }

    NumberAnimation {
        id: goingOut

        objectName: "goingOut"
        target: row
        property: "leaving"
        to: 1
        duration: Geometry.rowLeaveShare * Tokens.durationShort
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeOut
        onFinished: row.gone()
    }

    // Let go short of half, it settles back as a state change does (motion.md, "State changes").
    NumberAnimation {
        id: glidingBack

        target: row
        property: "pulled"
        to: 0
        duration: Tokens.durationShort
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeBase
    }

    Item {
        id: content

        objectName: "content"
        x: row.pulled + row.leaving * row.leaveDistance
        width: row.width
        height: row.height
        opacity: 1 - row.leaving

        Hairline {
            width: row.width
        }

        Picture {
            objectName: "icon"
            y: heading.y + (heading.height - height) / 2
            source: row.icon
            ground: row.ground
        }

        Body {
            id: heading

            objectName: "summary"
            x: Geometry.iconSize + Tokens.spaceS
            y: Geometry.hairline + Tokens.spaceS
            width: (sender.visible ? sender.x : when.x) - Tokens.spaceM - x
            text: row.summary
            textFormat: Text.PlainText
            font.weight: Tokens.fontWeightSemibold
            wrapMode: Text.NoWrap
            elide: Text.ElideRight

            OverflowTip {}
        }

        // The name and the time stand apart by a middle dot.
        Meta {
            id: dot

            objectName: "dot"
            visible: sender.visible
            x: when.x - width
            anchors.baseline: heading.baseline
            text: "·"
            leftPadding: Tokens.spaceXs
            rightPadding: Tokens.spaceXs
        }

        // Name and summary each may take half of the room between them; one that needs less leaves the rest to the other.
        Meta {
            id: sender

            objectName: "sender"
            readonly property real room: dot.x - Tokens.spaceM - heading.x
            visible: row.app !== ""
            x: dot.x - width
            width: Math.max(0, Math.min(implicitWidth, Math.max(room / 2, room - heading.implicitWidth)))
            anchors.baseline: heading.baseline
            text: row.app
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
            maximumLineCount: 1

            OverflowTip {}
        }

        Meta {
            id: when

            objectName: "time"
            // The parts of a row stand space-m apart (rekta.css:82).
            x: (row.removable ? remove.x - Tokens.spaceM : row.width) - width
            anchors.baseline: heading.baseline
            text: row.time
            wrapMode: Text.NoWrap
        }

        Body {
            id: detail

            objectName: "body"
            x: heading.x
            y: heading.y + heading.height
            width: row.width - x
            visible: text !== ""
            text: row.body
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            maximumLineCount: 1
            elide: Text.ElideRight

            OverflowTip {}
        }

        // A job's state under its words, across the words and the time: its status tag, then while it runs its bar over
        // the rest (Rekta's showcase, site/site.css:226–227; site/index.html:781). Once it ends, the bar is gone
        // (site/site.js:1136).
        Item {
            id: stateLine

            objectName: "stateLine"
            x: heading.x
            y: detail.visible ? detail.y + detail.height : heading.y + heading.height
            width: when.x + when.width - x
            height: tag.height
            visible: row.status !== ""

            StatusTag {
                id: tag

                objectName: "status"
                status: row.status
                word: row.statusWord
            }

            Progress {
                objectName: "progress"
                x: tag.width + Tokens.spaceS
                anchors.verticalCenter: tag.verticalCenter
                width: stateLine.width - x
                visible: row.progressShown
                value: row.progress
                label: row.summary
                valueText: ""
            }
        }

        // Hover and press lay `hover` over the row, as over a toast's text (rekta.css:1274).
        Rectangle {
            objectName: "tint"
            anchors.fill: parent
            color: Tokens.color.hover
            opacity: hover.hovered || tap.pressed ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Tokens.durationShort
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Tokens.easeBase
                }
            }
        }

        IconButton {
            id: remove

            objectName: "remove"
            visible: row.removable
            x: row.width - width
            y: heading.y + (heading.height - height) / 2
            variant: "quiet"
            icon: "close"
            label: "entfernen"
            onClicked: row.removing()
        }

        Row {
            id: offers

            objectName: "offers"
            x: heading.x - Tokens.controlPadding - Geometry.buttonBorder
            y: stateLine.visible ? stateLine.y + stateLine.height : detail.visible ? detail.y + detail.height : heading.y + heading.height
            visible: row.actionList.length > 0

            // The buttons stay as the verbs change, so a focused one keeps its focus and reads the new word.
            Repeater {
                model: row.verbSlots

                delegate: Button {
                    required property int index

                    visible: index < row.actionList.length
                    variant: "quiet"
                    text: row.actionList[index]?.text ?? ""
                    onClicked: row.actionPressed(row.actionList[index].identifier)
                }
            }
        }

        FocusRing {
            shown: row.activeFocus
        }
    }

    HoverHandler {
        id: hover

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: tap

        // A slow click is still a click.
        longPressThreshold: 0
        enabled: !row.going
        onTapped: eventPoint => {
            if (!row.overVerbs(eventPoint.position))
                row.pressed();
        }
    }

    DragHandler {
        id: pull

        objectName: "pull"
        target: null
        yAxis.enabled: false
        enabled: !row.going && row.removable

        onActiveTranslationChanged: {
            if (active)
                row.pulled = Math.max(0, activeTranslation.x);
        }
        onActiveChanged: {
            if (active)
                glidingBack.stop();
            else
                row.letGo();
        }
    }
}
