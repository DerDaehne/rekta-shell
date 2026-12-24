pragma ComponentBehavior: Bound

import QtQuick
import Rekta
import RektaShell.Picture
import Settings
import "../Panel/LookAndFeel.js" as LookAndFeel

// The settings app's window content: the places as a strip along the top (navigation.md, "Pivot"; rekta.css:316–363),
// each place a page of groups, and the stage, which shows what they do: beside the groups, on a narrow window above them.
// A place change goes sideways as Rekta's does, and back goes one place back through the places visited (navigation.md,
// "Places, history and back").
FocusScope {
    id: view

    // The settings the fields show and write; the app opens the gate to all of them.
    required property Layers settings
    // start.json, which "angeheftet" lists and changes: the app's StartFile.
    required property var startFile
    // The installed apps as the Start lists them, {id, name, icon}; null until they have been read.
    property var apps: null
    // What the machine says about tiling (TilingFacts).
    required property var tiling
    // The text of kdeglobals, which names Plasma's pair of light and dark global themes.
    property string kdeglobals
    readonly property alias toaster: toaster
    // A name a row cuts off shows whole as its tip (OverflowTip).
    readonly property bool overflowTips: true
    // Where the lists of its selects and comboboxes float (FloatAnchor).
    readonly property Item floatLayer: floats

    readonly property var places: [
        {
            title: "aussehen",
            groups: ["farben", "hintergrund", "abstände"]
        },
        {
            title: "start",
            groups: ["suche", "angeheftet", "zuletzt"]
        },
        {
            title: "steuerung",
            groups: ["kacheln"]
        },
        {
            title: "fenster",
            groups: ["anordnung"]
        },
        {
            title: "sitzung",
            groups: ["klänge", "problem melden"]
        }
    ]
    readonly property int place: pivot.currentIndex
    // What the settings are for, in words: the stage shows those of the one last touched, a screen reader hears each.
    readonly property alias words: stage.thought
    // The window's title is the place's, then the app (navigation.md, "Places, history and back").
    readonly property string windowTitle: `${places[place].title} · rekta einstellungen`
    // The same rule as the pivot's: sideways when wide and tall enough, else compact.
    readonly property int columns: Prefs.sizeClass(width, height) === "sideways" ? 2 : 1
    // The pivot and the pages stand space-xl in sideways and space-m in compact (rekta.css:1342; Panorama.inset).
    readonly property real inset: columns === 2 ? Tokens.spaceXl : Tokens.spaceM
    // Beside the stage the controls take half the room up to two and a half tile units, on a wide window a third.
    readonly property real sharedWidth: width - 2 * inset - Tokens.spaceXl
    readonly property real controlsWidth: columns === 1 ? width - 2 * inset : Math.max(sharedWidth / 3, Math.min(sharedWidth / 2, 2.5 * Tokens.tileUnit))
    // The controls and the stage two tile units each, with the gap between and the pivot's inset on both sides.
    readonly property real minimumWidth: 4 * Tokens.tileUnit + Tokens.spaceXl + 2 * Tokens.spaceXl
    // Taller than Rekta's short viewport, so the window stays sideways (layout.md, size classes), with a space-xl of
    // margin.
    readonly property real minimumHeight: Tokens.bpShortHeight + Tokens.spaceXl
    readonly property var escapeChoices: [
        {
            value: "close",
            text: "leert die suche und schließt den start"
        },
        {
            value: "back",
            text: "leert die suche, zurück zum ort davor"
        }
    ]
    // Under the strip of places, and under the sentence on a broken file while there is one.
    readonly property real contentTop: fault.visible ? fault.y + fault.height : pivot.y + pivot.height
    // How much room the shell's controls take, by the word on screen.
    readonly property var densityChoices: [
        {
            value: "auto",
            text: "automatisch"
        },
        {
            value: "comfortable",
            text: "bequem"
        },
        {
            value: "compact",
            text: "kompakt"
        }
    ]
    readonly property var groundChoices: [
        {
            value: "solid",
            text: "einfarbig"
        },
        {
            value: "rekta",
            text: "kachelmuster"
        },
        {
            value: "sky",
            text: "himmel"
        },
        {
            value: "picture",
            text: "eigenes bild"
        }
    ]
    readonly property int skyChoice: 2
    readonly property int pictureChoice: 3
    // The accents the picture sky brings, its default first (colour.md:362–367).
    readonly property var skyAccentChoices: [
        {
            value: "rose",
            text: "rosé"
        },
        {
            value: "himmel",
            text: "himmel"
        }
    ]
    readonly property Sky sky: Sky {}
    // Why sky cannot be chosen: its picture is missing, or Qt cannot read it, as without its WebP plugin.
    readonly property string skyReason: !sky.found ? "bild für himmel fehlt" : skyProbe.status === Image.Error ? "bild für himmel nicht lesbar" : ""
    // The person's own picture, read as far as its header to say why it cannot be chosen.
    readonly property PictureFile ownPicture: PictureFile {
        path: view.settings.value("backgroundPicture")
    }
    // Why the own picture cannot be chosen: none is chosen yet, its file is gone, or Qt finds no picture in it.
    readonly property string ownReason: ownPicture.path === "" ? "noch kein bild gewählt" : ownPicture.status === PictureFile.Missing ? "eigenes bild fehlt" : ownPicture.status === PictureFile.Unreadable ? "eigenes bild nicht lesbar" : ""
    // Rekta's advice on the picture just chosen, said once beneath the choice; the next choice takes it away
    // (shell.md:199–204).
    property string groundAdvice
    // The measuring whose answer is still wanted: every later choice overtakes it (site/site.js:1179–1220).
    property int groundMeasure: 0
    readonly property GroundCheck groundCheck: GroundCheck {
        onMeasured: (number, answer) => {
            if (number === view.groundMeasure)
                view.sayGround(view.adviceOn(answer));
        }
    }
    // The fields of the groups that have any, by group; a group without one says its fields are still to come.
    readonly property var contents: ({
            "farben": colourFields,
            "hintergrund": surfaceFields,
            "abstände": densityFields,
            "suche": escapeField,
            "angeheftet": pinnedField,
            "kacheln": tilesField,
            "anordnung": tilingFields,
            "zuletzt": recentField,
            "klänge": soundField
        })
    // Why the fields cannot be changed (forms.md, "Disabled controls say why"): a screen reader hears the short cause at
    // each control; cause and remedy stand once above every place, as one file holds them all.
    readonly property string disabledReason: settings.faultWord
    readonly property string problem: ({
            broken: "In settings.json steckt ein Fehler, rekta kann sie nicht lesen. Korrigiere oder lösche die Datei, dann kannst du hier wieder etwas ändern.",
            newer: "settings.json stammt von einer neueren Fassung von rekta. Aktualisiere rekta, dann kannst du hier wieder etwas ändern."
        })[settings.fault] ?? ""

    // The place whose page shows (or glides in), and the places left behind it, newest last.
    property int shownPlace: 0
    property var trail: []
    // The control that held the focus last: a window coming back hands it the focus again and, as in a browser, that
    // scrolls nothing.
    property Item lastFocus: null

    // What the host runs: Plasma's tool for the colour scheme, a list of words.
    signal run(var command)
    // The host opens the platform's file dialog and hands the picture chosen to choosePicture().
    signal pictureWanted
    // Words said politely to a screen reader.
    signal announced(string words)
    signal closeRequested

    function choiceIndex(key: string, choices: var): int {
        return choices.findIndex(choice => choice.value === settings.value(key));
    }

    // The default's words while the setting differs from it, else "".
    function presetWord(key: string, choices: var): string {
        return settings.differs(key) ? (choices.find(choice => choice.value === settings.preset(key))?.text ?? "") : "";
    }

    // On where the shell takes more contrast: set so, or following a system that asks for it.
    function contrastOn(): bool {
        return Prefs.moreContrastFor(settings.value("contrast"));
    }

    function contrastWord(value: string): string {
        return ({
                more: "an",
                normal: "aus"
            })[value] ?? "wie das system";
    }

    // On where the shell takes less transparency: set so, or following a system that asks for it.
    function transparencyReduced(): bool {
        return Prefs.reducedTransparencyFor(settings.value("transparency"));
    }

    function transparencyWord(value: string): string {
        return ({
                reduce: "an",
                normal: "aus"
            })[value] ?? "wie das system";
    }

    readonly property var themeSteps: ["hell", "dunkel", "dämmerung", "schwarz"]
    readonly property int duskStep: 2
    // Dusk while it is set, else the step the shell shows, or the one just chosen while Plasma has not yet switched its
    // scheme.
    readonly property int shownStep: settings.theme === "dusk" ? duskStep : chosenStep >= 0 ? chosenStep : themeStep()
    // The step chosen last that switches Plasma's scheme, while the switch is on its way.
    property int chosenStep: -1

    // The step of the system's scheme and the ground: black counts only while the scheme is dark, as the black ground
    // lies under the dark theme alone (platforms.md:78).
    function themeStep(): int {
        if (Prefs.resolvedTheme === "light")
            return 0;
        return settings.value("ground") === "black" ? 3 : 1;
    }

    // Dusk is the shell's own theme and leaves Plasma's scheme and the ground as they are; its variant follows the
    // scheme. The others set the scheme, Plasma's, the same switch as the panel's "dunkel": the shell follows the
    // system. "schwarz" is the dark scheme on the black ground; hell and dunkel leave the ground normal.
    function chooseTheme(step: int) {
        settings.set("theme", step === duskStep ? "dusk" : "system");
        if (step === duskStep)
            return;
        const dark = step !== 0;
        // Against the step already asked for, so a change of mind before Plasma has switched is sent too; with dusk
        // just written away, that is the scheme's step.
        if (dark !== (shownStep !== 0))
            run(LookAndFeel.command(dark, kdeglobals));
        chosenStep = dark !== (Prefs.resolvedTheme === "dark") ? step : -1;
        settings.set("ground", step === 3 ? "black" : "normal");
    }

    // The default the theme has without the user's file, while the file sets another: dusk first, then the ground.
    function themePresetWord(): string {
        if (settings.differs("theme"))
            return settings.preset("theme") === "dusk" ? "dämmerung" : "nicht dämmerung";
        if (settings.differs("ground"))
            return settings.preset("ground") === "black" ? "schwarz" : "nicht schwarz";
        return "";
    }

    // The shell shows a ground it does not know as plain bg, so the choice says so too.
    function groundIndex(): int {
        return Math.max(0, choiceIndex("background", groundChoices));
    }

    // An accent sky does not bring is its default, as the shell shows it (Layers.accent).
    function skyAccentIndex(): int {
        return Math.max(0, choiceIndex("skyAccent", skyAccentChoices));
    }

    // Why each ground cannot be chosen now, "" where it can: sky without its picture, the own picture until one is chosen
    // (site/index.html:819) or while it cannot be shown.
    function groundReason(index: int): string {
        return index === skyChoice ? skyReason : index === pictureChoice ? ownReason : "";
    }

    function closedGrounds(): var {
        return groundChoices.map((choice, index) => index).filter(index => groundReason(index) !== "");
    }

    // Every choice of a ground counts: it takes the advice away and overtakes a measuring still running. The own picture
    // is measured as seen in the theme on screen, once (shell.md:173–180); sky brings its theme dusk, once, and the theme
    // stays free to choose (shell.md:167–169).
    function chooseGround(index: int) {
        const value = groundChoices[index].value;
        if (!settings.set("background", value))
            return;
        if (value === "sky")
            settings.set("theme", "dusk");
        sayGround("");
        groundMeasure = value === "picture" ? groundCheck.measure(settings.value("backgroundPicture"), Tokens.color.bg, Tokens.color.glass) : 0;
    }

    // A picture from the file dialog becomes the ground at once; its advice follows once it is measured.
    function choosePicture(file: url) {
        const path = groundCheck.pathOf(file);
        if (path !== "" && settings.set("backgroundPicture", path))
            chooseGround(pictureChoice);
    }

    // Rekta's advice in the person's terms: none for a calm picture that keeps the glass grey.
    function adviceOn(answer: var): string {
        if (!answer.picture)
            return "Dieses Bild kann rekta nicht zeigen. Nimm ein anderes.";
        if (!answer.calm && !answer.grey)
            return "Dieses Bild ist unruhig und färbt das Glas. Glas und Schrift bleiben lesbar.";
        if (!answer.calm)
            return "Dieses Bild ist unruhig. Glas und Schrift bleiben lesbar.";
        return answer.grey ? "" : "Dieses Bild färbt das Glas. Die Schrift bleibt lesbar.";
    }

    // The advice comes after the choice, once it is measured, so it is said politely too.
    function sayGround(words: string) {
        groundAdvice = words;
        if (words === "")
            return;
        Accessible.announce(words, Accessible.Polite);
        announced(words);
    }

    // Escape goes back only when nothing nearer wants it, not from a text field (navigation.md, "Places, history and
    // back"); a field takes its Escape itself.
    function goesBack(event: KeyEvent): bool {
        if (event.key === Qt.Key_Escape)
            return KeyLayers.escapeIsFree(view.Window.activeFocusItem);
        return event.key === Qt.Key_Back || (event.key === Qt.Key_Left && (event.modifiers & Qt.AltModifier) !== 0);
    }

    // Focus that lands in the shown page brings its control whole into view, ring included (accessibility.md: a container that
    // scrolls a focus into view brings its ring with it).
    function revealFocus(item: Item) {
        const page = pages.itemAt(shownPlace);
        for (let at = item; at; at = at.parent) {
            if (at === page) {
                Reveal.intoView(item, item.height, Geometry.focusRingReach);
                return;
            }
        }
    }

    // The stage tells of the setting `item` stands in, if it stands in one.
    function explain(item: Item) {
        for (let at = item; at; at = at.parent) {
            const setting = at as Setting;
            if (setting) {
                words.tellOf(setting.about);
                return;
            }
        }
    }

    // The same for what lies at `point`; an open list covers the settings beneath it.
    function explainAt(point: point) {
        if (floats.childAt(point.x, point.y))
            return;
        let item = pages.itemAt(shownPlace);
        while (item && !(item as Setting)) {
            const inside = view.mapToItem(item, point);
            item = item.childAt(inside.x, inside.y);
        }
        explain(item);
    }

    function showPlace(index: int) {
        if (index === shownPlace)
            return;
        trail.push(shownPlace);
        turnTo(index, index < shownPlace);
    }

    // Back is one place back, in the order visited; at the top place it does nothing and never closes the window.
    function goBack() {
        if (trail.length === 0)
            return;
        const index = trail.pop();
        pivot.currentIndex = index;
        turnTo(index, true);
    }

    function turnTo(index: int, back: bool) {
        turner.go(pages.itemAt(shownPlace), pages.itemAt(index), {
            back: back,
            waves: page => turner.inWaves(page.sections())
        });
        shownPlace = index;
    }

    // The window is a plain item to its content, so the view takes the keys itself.
    focus: true

    // Open lists and tips take their keys first (the key layers), then the place. Escape never closes the window:
    // Rekta has no hidden way out. Ctrl+W and the frame do.
    Keys.onPressed: event => {
        if (KeyLayers.dispatch(event, Window.activeFocusItem))
            return;
        if (goesBack(event))
            goBack();
        else if (event.key === Qt.Key_W && (event.modifiers & Qt.ControlModifier))
            closeRequested();
        else
            return;
        event.accepted = true;
    }

    // The mouse's back button; Qt on Wayland reports every wl_pointer event, the mouse's too, as a TouchPad, never a finger.
    TapHandler {
        acceptedButtons: Qt.BackButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onTapped: view.goBack()
    }

    // A choice made in a field ends its binding; it comes back, so a refused write shows what the shell has.
    Component {
        id: escapeField

        Setting {
            label: "escape"
            about: "searchEscape"

            Select {
                objectName: "searchEscape"
                description: view.words.spoken("searchEscape")
                whyElsewhere: true
                disabledReason: view.disabledReason
                width: parent.width
                label: "escape in der suche"
                options: view.escapeChoices
                currentIndex: view.choiceIndex("searchEscape", view.escapeChoices)
                onActivated: index => {
                    view.settings.set("searchEscape", view.escapeChoices[index].value);
                    currentIndex = Qt.binding(() => view.choiceIndex("searchEscape", view.escapeChoices));
                }
            }
        }
    }

    Component {
        id: densityFields

        Setting {
            width: parent.width
            about: "density"

            Segments {
                objectName: "density"
                description: view.words.spoken("density")
                whyElsewhere: true
                disabledReason: view.disabledReason
                label: "abstände"
                options: view.densityChoices.map(choice => choice.text)
                currentIndex: view.choiceIndex("density", view.densityChoices)
                onActivated: index => {
                    view.settings.set("density", view.densityChoices[index].value);
                    currentIndex = Qt.binding(() => view.choiceIndex("density", view.densityChoices));
                }
            }
        }
    }

    // Two fields, a default block gap apart (the token space-m).
    Component {
        id: colourFields

        Column {
            spacing: Tokens.spaceM

            Setting {
                width: parent.width
                label: "thema"
                about: "theme"

                Segments {
                    id: themeSegments

                    objectName: "theme"
                    description: view.words.spoken("theme")
                    whyElsewhere: true
                    label: "thema"
                    // Segments only where their options fit on one line, else a Select (forms.md); the focus goes along.
                    readonly property bool fits: optionsWidth <= parent.width

                    visible: fits
                    onFitsChanged: {
                        if (fits && themeSelect.activeFocus)
                            forceActiveFocus();
                        else if (!fits && activeFocus)
                            themeSelect.forceActiveFocus();
                    }
                    disabledReason: view.disabledReason
                    options: view.themeSteps
                    currentIndex: view.shownStep
                    onActivated: index => {
                        view.chooseTheme(index);
                        currentIndex = Qt.binding(() => view.shownStep);
                    }
                }

                Select {
                    id: themeSelect

                    objectName: "themeSelect"
                    description: view.words.spoken("theme")
                    whyElsewhere: true
                    visible: !themeSegments.visible
                    width: parent.width
                    disabledReason: view.disabledReason
                    label: "thema"
                    options: view.themeSteps.map(step => ({
                                text: step,
                                value: step
                            }))
                    currentIndex: view.shownStep
                    onActivated: index => {
                        view.chooseTheme(index);
                        currentIndex = Qt.binding(() => view.shownStep);
                    }
                }
            }

            Setting {
                width: parent.width
                about: "contrast"

                Toggle {
                    objectName: "contrast"
                    description: view.words.spoken("contrast")
                    whyElsewhere: true
                    width: parent.width
                    asRow: true
                    disabledReason: view.disabledReason
                    label: "mehr kontrast"
                    onWord: "an"
                    offWord: "aus"
                    checked: view.contrastOn()
                    onToggled: {
                        view.settings.set("contrast", checked ? "more" : "normal");
                        checked = Qt.binding(() => view.contrastOn());
                    }
                }
            }
        }
    }

    // The fields a default block gap apart (the token space-m); the accent only while the ground is sky, as it comes
    // with the picture.
    Component {
        id: surfaceFields

        Column {
            spacing: Tokens.spaceM

            Setting {
                width: parent.width
                label: "muster und bild"
                about: "background"

                // The advice on a picture just chosen stands right beneath the choice (shell.md:199–204).
                Column {
                    width: parent.width
                    spacing: Tokens.spaceXs

                    Segments {
                        id: groundChoice

                        objectName: "background"
                        description: view.words.spoken("background")
                        whyElsewhere: true
                        label: "muster und bild"
                        // Segments only where their options fit on one line, else a Select (forms.md:208–209); the focus
                        // goes along.
                        readonly property bool fits: optionsWidth <= parent.width

                        visible: fits
                        onFitsChanged: {
                            if (fits && groundSelect.activeFocus)
                                forceActiveFocus();
                            else if (!fits && activeFocus)
                                groundSelect.forceActiveFocus();
                        }
                        width: parent.width
                        disabledReason: view.disabledReason
                        disabledOptions: view.closedGrounds()
                        disabledOptionsReason: view.closedGrounds().map(index => view.groundReason(index)).join("; ")
                        options: view.groundChoices.map(choice => choice.text)
                        currentIndex: view.groundIndex()
                        onActivated: index => {
                            view.chooseGround(index);
                            currentIndex = Qt.binding(() => view.groundIndex());
                        }
                    }

                    Select {
                        id: groundSelect

                        objectName: "backgroundSelect"
                        description: view.words.spoken("background")
                        whyElsewhere: true
                        visible: !groundChoice.visible
                        width: parent.width
                        disabledReason: view.disabledReason
                        label: "muster und bild"
                        options: view.groundChoices.map((choice, index) => ({
                                    text: choice.text,
                                    value: choice.value,
                                    disabledReason: view.groundReason(index)
                                }))
                        currentIndex: view.groundIndex()
                        onActivated: index => {
                            view.chooseGround(index);
                            currentIndex = Qt.binding(() => view.groundIndex());
                        }
                    }

                    SpokenHint {
                        objectName: "groundAdvice"
                        width: parent.width
                        visible: text !== ""
                        text: view.groundAdvice
                    }

                    Button {
                        objectName: "choosePicture"
                        text: "bild wählen…"
                        disabledReason: view.disabledReason
                        whyElsewhere: true
                        onClicked: view.pictureWanted()
                    }
                }
            }

            Setting {
                readonly property bool sky: view.settings.value("background") === "sky"

                width: parent.width
                visible: sky
                label: "akzent"
                about: "skyAccent"
                // Gone with another ground while it holds the focus (a change to the file), it hands the focus to the ground.
                onSkyChanged: {
                    if (!sky && skyAccentChoice.activeFocus)
                        (groundChoice.visible ? groundChoice : groundSelect).forceActiveFocus();
                }

                Segments {
                    id: skyAccentChoice

                    objectName: "skyAccent"
                    description: view.words.spoken("skyAccent")
                    whyElsewhere: true
                    label: "akzent"
                    width: parent.width
                    disabledReason: view.disabledReason
                    options: view.skyAccentChoices.map(choice => choice.text)
                    currentIndex: view.skyAccentIndex()
                    onActivated: index => {
                        view.settings.set("skyAccent", view.skyAccentChoices[index].value);
                        currentIndex = Qt.binding(() => view.skyAccentIndex());
                    }
                }
            }


            Setting {
                width: parent.width
                about: "transparency"

                Toggle {
                    objectName: "transparency"
                    description: view.words.spoken("transparency")
                    whyElsewhere: true
                    width: parent.width
                    asRow: true
                    disabledReason: view.disabledReason
                    label: "weniger transparenz"
                    onWord: "an"
                    offWord: "aus"
                    checked: view.transparencyReduced()
                    onToggled: {
                        view.settings.set("transparency", checked ? "reduce" : "normal");
                        checked = Qt.binding(() => view.transparencyReduced());
                    }
                }
            }
        }
    }

    Component {
        id: recentField

        Setting {
            about: "showRecent"

            Toggle {
                objectName: "showRecent"
                description: view.words.spoken("showRecent")
                whyElsewhere: true
                width: parent.width
                asRow: true
                disabledReason: view.disabledReason
                label: "im start zeigen"
                Accessible.name: "zuletzt im start zeigen"
                onWord: "an"
                offWord: "aus"
                checked: view.settings.value("showRecent")
                onToggled: {
                    view.settings.set("showRecent", checked);
                    checked = Qt.binding(() => view.settings.value("showRecent"));
                }
            }
        }
    }

    Component {
        id: soundField

        Setting {
            about: "sounds"

            Toggle {
                objectName: "sounds"
                description: view.words.spoken("sounds")
                whyElsewhere: true
                width: parent.width
                asRow: true
                disabledReason: view.disabledReason
                label: "abspielen"
                Accessible.name: "klänge abspielen"
                onWord: "an"
                offWord: "aus"
                checked: view.settings.value("sounds")
                onToggled: {
                    view.settings.set("sounds", checked);
                    checked = Qt.binding(() => view.settings.value("sounds"));
                }
            }
        }
    }

    Component {
        id: pinnedField

        Setting {
            about: "pins"

            PinnedApps {
                width: parent.width
                file: view.startFile
                apps: view.apps
                toaster: view.toaster
                description: view.words.spoken("pins")
            }
        }
    }

    Component {
        id: tilesField

        Setting {
            about: "panelWide"

            PanelTileSizes {
                width: parent.width
                settings: view.settings
                description: view.words.spoken("panelWide")
            }
        }
    }

    Component {
        id: tilingFields

        TilingFields {
            settings: view.settings
            facts: view.tiling
            faultReason: view.disabledReason
            words: view.words
        }
    }

    Component {
        id: comingSoon

        SpokenHint {
            text: "Kommt noch."
        }
    }

    // Reads the picture once, off the GUI thread, and keeps a single pixel of it.
    Image {
        id: skyProbe

        visible: false
        source: view.sky.url
        sourceSize: Qt.size(1, 1)
        asynchronous: true
        cache: false
    }

    // The step stands until Plasma has switched, or for as long as a switch may take.
    Connections {
        target: Prefs

        function onResolvedThemeChanged() {
            view.chosenStep = -1;
        }
    }

    Connections {
        target: view.Window.window

        function onActiveFocusItemChanged() {
            const now = view.Window.window.activeFocusItem;
            if (!now || now === view.lastFocus)
                return;
            view.lastFocus = now;
            view.revealFocus(now);
            view.explain(now);
        }
    }

    Timer {
        // Plasma applies a global theme in about a second; a refused switch leaves the shown step as the system has it.
        interval: 3000
        running: view.chosenStep >= 0
        onTriggered: view.chosenStep = -1
    }

    PlaceTurn {
        id: turner

        objectName: "turn"
        mirrored: view.LayoutMirroring.enabled
    }

    Pivot {
        id: pivot

        objectName: "pivot"
        focus: true
        x: view.inset
        // Clear of the window's edge, so the ring of its title is whole.
        y: view.columns === 2 ? Tokens.spaceM : Tokens.spaceS
        width: view.width - 2 * view.inset
        level: "nav"
        titles: view.places.map(place => place.title)
        placeWidth: view.width
        viewportHeight: view.height
        onSelected: index => view.showPlace(index)
    }

    SpokenHint {
        id: fault

        objectName: "fault"
        x: view.inset
        y: pivot.y + pivot.height + Tokens.spaceS
        width: view.width - 2 * view.inset
        visible: text !== ""
        text: view.problem
    }

    Repeater {
        id: pages

        model: view.places

        delegate: Item {
            id: page

            required property var modelData
            required property int index

            // Each group moves as one, its heading with its fields.
            function sections(): var {
                return Array.from({
                    length: groups.count
                }, (_, k) => [groups.itemAt(k)]);
            }

            objectName: `page-${index}`
            x: view.inset
            y: stage.beside ? view.contentTop : stage.y + stage.height
            width: view.controlsWidth
            height: view.height - y
            visible: index === 0

            // The scroller clips, so it reaches to the edges of the window or the stage: no ring and no group on its way sideways
            // is cut at the page's.
            Scroller {
                objectName: `scroll-${page.index}`
                x: -view.inset
                width: stage.beside ? stage.x : view.width
                height: page.height
                clip: true
                contentWidth: width
                contentHeight: grid.height
                flickableDirection: Flickable.VerticalFlick

                Column {
                    id: grid

                    x: view.inset

                    Repeater {
                        id: groups

                        model: page.modelData.groups

                        delegate: Column {
                            id: group

                            required property string modelData
                            required property int index

                            objectName: `group-${modelData}`
                            width: page.width
                            // A section: space-xl above and below, its title space-l above what follows; stacked, one stands space-xl below the
                            // one before it with no line between (layout.md:88–149; rekta.css:1346–1349).
                            topPadding: index > 0 ? 0 : Tokens.spaceXl
                            bottomPadding: Tokens.spaceXl
                            spacing: Tokens.spaceL

                            GroupHeading {
                                width: group.width
                                placeWidth: view.width
                                text: group.modelData
                                Accessible.role: Accessible.Heading
                                Accessible.name: text
                            }
                            Loader {
                                width: group.width
                                sourceComponent: view.contents[group.modelData] ?? comingSoon
                            }
                        }
                    }
                }
            }
        }
    }

    // A short window keeps its room for the controls: there the stage is its sentence alone.
    Stage {
        id: stage

        objectName: "stage"
        app: view
        beside: view.columns === 2
        pictured: view.height > Tokens.bpShortHeight
        x: beside ? view.inset + view.controlsWidth + Tokens.spaceXl : view.inset
        y: view.contentTop + (beside ? Tokens.spaceXl : Tokens.spaceS)
        width: view.width - view.inset - x
        height: implicitHeight
        maximumHeight: beside ? view.height - y - Tokens.spaceXl : (view.height - y) / 2
    }

    // The app has no app bar: its toasts hang from the top centre, as Rekta's do sideways (rekta.css:1390–1404, :1633).
    Toaster {
        id: toaster

        objectName: "toaster"
        width: view.width
        hangsFromTop: true
        undoWord: "rückgängig"
    }

    // The lists of its selects and comboboxes, over everything but the tip.
    Item {
        id: floats

        objectName: "floats"
        anchors.fill: parent
        z: Tokens.layerFloat
    }

    // The tip of any control in the window, over everything.
    Tooltip {
        readonly property var place: target ? Placement.tip(parent.mapFromItem(target, 0, 0, target.width, target.height), Qt.size(width, height), area) : null

        objectName: "tip"
        area: Qt.size(view.width, view.height)
        x: place?.x ?? 0
        y: place?.y ?? 0
        side: place?.side ?? "above"
    }

    // Only a pointer that moves explains: one at rest does not when the page scrolls beneath it.
    HoverHandler {
        property point last

        onPointChanged: {
            if (point.position === last)
                return;
            last = point.position;
            view.explainAt(last);
        }
    }

    InputWatch {
        onPressed: at => view.explainAt(at)
    }
}
