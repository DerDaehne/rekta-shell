import QtQml
import Settings

// What the stage says under its picture: the name of one setting, the choice that holds, large, and one sentence on it.
// The words of a choice are its control's own.
QtObject {
    id: words

    // The app's view (SettingsView), whose controls show the same values.
    required property var app
    required property TilingState tiling
    // How many pinned apps the picture shows.
    required property int pinned
    // The index of the place that shows.
    required property int place
    // The setting it speaks of: the one changed last, else the one the place opens with.
    property string about: opensWith[0]
    readonly property string name: thoughts[about].name
    readonly property string word: thoughts[about].word
    readonly property string sentence: thoughts[about].says

    readonly property var opensWith: ["theme", "pins", "panelWide", "tilingWide", "sounds"]
    // The settings of each place. Of two that change at once the first counts: a new ground brings its theme along.
    readonly property var told: [["background", "skyAccent", "theme", "contrast", "transparency", "density"], ["pins", "searchEscape", "showRecent"], ["panelWide"], ["tiling", "tilingWide", "tilingTall", "tilingGap"], ["sounds"]]
    // What each setting is at, to tell which one changed.
    readonly property var held: Object.keys(thoughts).reduce((all, key) => Object.assign(all, { [key]: thoughts[key].at ?? thoughts[key].word }), {})
    property var heldBefore: null

    // By setting: its name, its choice, a sentence, and `at` where the words alone do not tell one state from another.
    readonly property var thoughts: ({
            theme: {
                name: "thema",
                word: app.themeSteps[app.shownStep],
                says: ["Heller Grund, dunkle Schrift.", "Dunkler, warmer Grund.", "Die Farben des Abendhimmels, hell oder dunkel wie dein System.", "Reines Schwarz. Das spart Strom auf OLED-Bildschirmen."][app.shownStep]
            },
            contrast: {
                name: "mehr kontrast",
                word: onOff(app.contrastOn()),
                says: "Jeder Text hebt sich stärker ab, und Glas wird deckend."
            },
            background: {
                name: "muster und bild",
                word: app.groundChoices[app.groundIndex()].text,
                says: ["Nur eine ruhige Farbe hinter den Fenstern.", "Ein blasser Abdruck von Kacheln, unten rechts.", "Ein weicher Abendhimmel. Er bringt das Thema Dämmerung mit.", "Ein Bild, das du selbst wählst."][app.groundIndex()]
            },
            skyAccent: {
                name: "akzent",
                word: app.skyAccentChoices[app.skyAccentIndex()].text,
                says: "Die Farbe für den Hauptknopf, die Auswahl und den Fokusring."
            },
            transparency: {
                name: "weniger transparenz",
                word: onOff(app.transparencyReduced()),
                says: "Glas wird deckend, nichts dahinter verschwimmt."
            },
            density: {
                name: "abstände",
                word: chosen("density", app.densityChoices),
                says: densitySays(app.settings.value("density"))
            },
            pins: {
                name: "angeheftet",
                word: counted(pinned),
                says: "Groß steht, was du oft brauchst. Gelöste Apps bleiben installiert.",
                at: JSON.stringify(app.startFile.list)
            },
            searchEscape: {
                name: "escape in der suche",
                word: chosen("searchEscape", app.escapeChoices),
                says: app.settings.value("searchEscape") === "back" ? "Escape leert die Suche, der Start bleibt offen." : "Einmal Escape, und du bist wieder bei deinen Fenstern."
            },
            showRecent: {
                name: "zuletzt zeigen",
                word: onOff(app.settings.value("showRecent")),
                says: "Die zuletzt geöffneten Dateien als letzter Abschnitt im Start."
            },
            panelWide: {
                name: "kacheln im seitenpanel",
                word: wideWord(PanelTiles.areas.filter(area => PanelTiles.isWide(app.settings.value("panelWide"), area.key)).length),
                says: "Klein ist die halbe Breite, breit die ganze.",
                at: JSON.stringify(app.settings.value("panelWide"))
            },
            tiling: {
                name: "fenster kacheln",
                word: onOff(tiling.tiles),
                says: tiling.tiles ? "Fenster ordnen sich von selbst an, statt sich zu verdecken." : arrangementSays("free")
            },
            tilingWide: {
                name: "breiter bildschirm",
                word: arranged(tiling.wideNow),
                says: arrangementSays(tiling.wideNow)
            },
            tilingTall: {
                name: "hochkanter bildschirm",
                word: arranged(tiling.tallNow),
                says: arrangementSays(tiling.tallNow)
            },
            tilingGap: {
                name: "abstand",
                word: tiling.gapFrom !== "" ? "eigener" : tiling.gapChoices.find(option => option.value === tiling.choices.gap.value).text,
                says: "Der Platz zwischen den Fenstern und am Rand."
            },
            sounds: {
                name: "klänge",
                word: onOff(app.settings.value("sounds")),
                says: "Ein Klang, wenn eine Meldung ankommt, etwas nicht geht oder du die Lautstärke stellst."
            }
        })

    function onOff(on: bool): string {
        return on ? "an" : "aus";
    }

    function chosen(key: string, choices: var): string {
        return choices.find(choice => choice.value === app.settings.value(key))?.text ?? choices[0].text;
    }

    function densitySays(value: string): string {
        if (value === "comfortable")
            return "Größere Ziele für Hand und Auge.";
        return value === "compact" ? "Enger, es passt mehr auf den Schirm." : "Richtet sich nach Maus oder Finger, zurzeit kompakt.";
    }

    function counted(apps: int): string {
        return apps === 1 ? "1 app" : `${apps} apps`;
    }

    function wideWord(wide: int): string {
        return wide === 0 ? "alle klein" : `${wide} breit`;
    }

    function arranged(value: string): string {
        return tiling.wordOf(value) || "eigene anordnung";
    }

    function arrangementSays(value: string): string {
        return ({
                left: "Eins führt, die anderen stehen rechts untereinander.",
                columns: "Alle gleich breit, von links nach rechts.",
                top: "Eins führt, die anderen stehen darunter.",
                halves: "Jedes neue Fenster teilt den letzten Platz.",
                free: "Fenster liegen frei, auch übereinander."
            })[value] ?? "Es gilt, was du selbst eingetragen hast.";
    }

    // Once all that one choice brings has changed.
    function followChange() {
        const changed = heldBefore ? told[place].find(key => held[key] !== heldBefore[key]) : undefined;
        heldBefore = held;
        if (changed !== undefined)
            about = changed;
    }

    onHeldChanged: Qt.callLater(followChange)
    onPlaceChanged: about = opensWith[place]
    Component.onCompleted: heldBefore = held
}
