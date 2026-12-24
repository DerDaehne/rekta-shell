pragma ComponentBehavior: Bound

import QtQuick
import RektaShell.Picture
import Rekta
import Settings
import Start

// The stage: a small screen that acts out every choice of the settings app, with what holds written large beneath it. It
// reads the values the controls show and changes none; the keyboard, the pointer and a finger pass it by, and a screen
// reader hears one sentence. The place picks its scene. At the place "fenster" a tall screen stands beside the wide one.
Item {
    id: stage

    // The app's view (SettingsView), whose controls show the same values.
    required property var app
    // The room for the picture and its words; the picture grows with the width as far as the height lets it.
    property real maximumHeight: Infinity
    // Beside the controls, else above them, where the words are smaller.
    property bool beside: true
    // Without its picture only the sentence is left.
    property bool pictured: true
    readonly property alias thought: stageWords

    readonly property int place: app.shownPlace
    readonly property string scene: ["windows", "start", "panel", "windows", "windows"][place]
    readonly property bool two: place === 3
    // How far the wide screen has made room for the tall one, 0 to 1.
    property real split: two ? 1 : 0
    readonly property real gap: beside ? Tokens.spaceL : Tokens.spaceM
    // Room for a sentence of two lines, so the picture stays as large when one of them is short.
    readonly property real wordsHeight: pictured ? Math.max(words.height, words.heightOfTwoLines) : Math.max(sentence.height, 2 * sentence.lineHeight)
    readonly property real pictureRoom: Math.max(0, maximumHeight - wordsHeight - words.space)
    readonly property real aloneWidth: pictured ? Math.min(width, pictureRoom * wide.ratio) : 0
    // The width of the wide screen when both stand side by side, equally high, in that same width.
    readonly property real sharedWidth: (aloneWidth - gap) * wide.ratio / (wide.ratio + 1 / wide.ratio)
    readonly property string escapeDoes: app.settings.value("searchEscape")
    // The Start's tiles, each with a key it keeps wherever it goes: its app, and how often that app came before.
    readonly property var pins: pinnedTiles()
    // A play of Escape in the search: "typed", then "closed" where Escape closes the Start; "" at rest.
    property string play
    // The words the app opens with are simply there.
    property bool opened: false

    // What is typed in the small Start stands and the closed Start stays closed for as long as a level display does.
    function playEscape() {
        play = scene === "start" ? "typed" : "";
        if (play !== "")
            beat.restart();
    }

    function playOn() {
        play = play === "typed" && escapeDoes === "close" ? "closed" : "";
        if (play !== "")
            beat.restart();
    }

    function pinnedTiles(): var {
        const seen = Object.create(null);
        return Rules.pinnedApps(app.apps, app.startFile.list).map(app => {
            seen[app.id] = (seen[app.id] ?? 0) + 1;
            return { key: `${app.id}#${seen[app.id]}`, name: app.name, icon: app.icon, columns: app.columns, rows: app.rows };
        });
    }

    implicitHeight: words.y + wordsHeight
    enabled: false
    Accessible.role: Accessible.Graphic
    Accessible.name: `So sieht es aus: ${stage.thought.name}, ${stage.thought.word}.`
    onSceneChanged: play = ""
    onEscapeDoesChanged: playEscape()
    Component.onCompleted: opened = true

    Behavior on split {
        Glide {}
    }

    Timer {
        id: beat

        interval: Tokens.durationLevel
        onTriggered: stage.playOn()
    }

    TilingState {
        id: tilingState

        settings: stage.app.settings
        facts: stage.app.tiling
    }

    StageWords {
        id: stageWords

        app: stage.app
        tiling: tilingState
        pinned: stage.pins.length
        place: stage.place
        onNameChanged: {
            fadesIn.stop();
            if (stage.opened)
                stepsIn.restart();
        }
        onWordChanged: {
            if (stage.opened && !stepsIn.running)
                fadesIn.restart();
        }
    }

    component SmallScreen: StageScreen {
        readonly property string background: stage.app.settings.value("background")
        readonly property PictureFile own: stage.app.ownPicture

        solid: background !== "rekta"
        picture: background === "sky" ? stage.app.sky.url : background === "picture" && stage.app.ownReason === "" ? own.url : ""
        pictureSize: background === "sky" ? stage.app.sky.size : own.size
        pictureTurned: background === "picture" && own.turned
        gaps: tilingState.gapsNow
    }

    SmallScreen {
        id: wide

        objectName: "wideScreen"
        visible: stage.pictured
        width: Math.round(stage.aloneWidth + (stage.sharedWidth - stage.aloneWidth) * stage.split)
        height: Math.round(implicitHeight)
        restingWidth: stage.aloneWidth
        scene: stage.play === "closed" ? "windows" : stage.scene
        // Two loose windows leave the ground in sight; at the other places the windows stand as they are arranged.
        arrangement: stage.place === 0 ? "free" : tilingState.wideNow
        windows: stage.place === 0 ? 2 : WindowBoxes.count
        typed: stage.play === "typed" ? "bild" : ""
        recent: stage.app.settings.value("showRecent")
        pins: stage.pins
        panelTiles: PanelTiles.areas.map(area => ({ key: area.key, name: area.name, glyph: area.glyph, columns: PanelTiles.columnsOf(stage.app.settings.value("panelWide"), area.key), rows: 1 }))
    }

    Loader {
        x: wide.width + stage.gap
        width: Math.round(wide.height / wide.ratio)
        height: wide.height
        active: stage.pictured && (stage.two || stage.split > 0)
        visible: opacity > 0
        opacity: stage.split

        sourceComponent: SmallScreen {
            objectName: "tallScreen"
            tall: true
            // As high as the wide one, so the two share one copy of the picture.
            readScale: wide.readScale / wide.ratio
            arrangement: tilingState.tallNow
        }
    }

    // Another setting's words step in sideways, another choice of the same one fades in (motion.md, "Step sideways", "State").
    ParallelAnimation {
        id: stepsIn

        NumberAnimation {
            target: step
            property: "x"
            from: Tokens.slideDistance
            to: 0
            duration: 0.75 * Tokens.durationModerate
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeOut
        }
        NumberAnimation {
            target: words
            property: "opacity"
            from: 0
            to: 1
            duration: 0.75 * Tokens.durationModerate
            easing.type: Easing.Bezier
            easing.bezierCurve: Tokens.easeOut
        }
    }

    NumberAnimation {
        id: fadesIn

        target: words
        property: "opacity"
        from: 0
        to: 1
        duration: Tokens.durationShort
        easing.type: Easing.Bezier
        easing.bezierCurve: Tokens.easeBase
    }

    Column {
        id: words

        // From the picture to its words.
        readonly property real space: stage.beside ? Tokens.spaceM : Tokens.spaceS

        readonly property real heightOfTwoLines: kicker.height + word.lineHeight + 2 * sentence.lineHeight + 2 * spacing

        objectName: "words"
        y: stage.pictured ? wide.height + space : 0
        width: stage.width
        spacing: Tokens.spaceXs
        transform: Translate {
            id: step
        }

        Kicker {
            id: kicker

            objectName: "kicker"
            width: parent.width
            visible: stage.pictured
            text: stage.thought.preset === "" ? stage.thought.name : `${stage.thought.name} · vorgabe: ${stage.thought.preset}`
        }
        Title {
            id: word

            objectName: "word"
            width: parent.width
            placeWidth: stage.app.width
            font.pixelSize: Tokens.fluid(stage.beside ? Tokens.fontSizeTitle : Tokens.fontSizeLead, placeWidth)
            font.weight: Tokens.fontWeightLight
            visible: stage.pictured
            text: stage.thought.word
        }
        Body {
            id: sentence

            objectName: "sentence"
            width: parent.width
            text: stage.thought.sentence
        }
    }
}
