.pragma library

// How windows tile, as pure functions: the choices of settings.json in the shell's own words, and the kwinrc the rekta
// session's KWin reads for them. Only this file knows the keys and layout names of the script that tiles, Krohnkite.

// The values of each setting, the shell's own first.
const values = {
    tiling: ["system", "on", "off"],
    tilingWide: ["left", "columns", "free"],
    tilingTall: ["top", "halves", "free"],
    tilingGap: ["none", "narrow", "wide"]
};

const layouts = { left: "tile", columns: "columns", top: "stacked", halves: "binarytree", free: "floating" };
const gapKeys = ["screenGapBetween", "screenGapLeft", "screenGapRight", "screenGapTop", "screenGapBottom"];
// The id KWin knows the script by.
const script = "krohnkite";
const layoutKey = "screenDefaultLayout";
const header = [
    "# Written by rekta-shell for its own session, anew on every change: choose in \"rekta einstellungen\" or in",
    "# ~/.config/rekta-shell/settings.json. A key marked [$i] was chosen there and wins over your ~/.config/kwinrc."
];

function isValid(key, value) {
    return values[key].includes(value);
}

// One setting of a `Layers`: its value, and whether the person chose it. A value there is none of counts as not set.
function choiceOf(settings, key) {
    const own = settings.userValues[key];
    if (isValid(key, own))
        return { value: own, chosen: true };
    const preset = settings.nixValues[key];
    return { value: isValid(key, preset) ? preset : values[key][0], chosen: false };
}

function choicesOf(settings) {
    return {
        tiling: choiceOf(settings, "tiling"),
        wide: choiceOf(settings, "tilingWide"),
        tall: choiceOf(settings, "tilingTall"),
        gap: choiceOf(settings, "tilingGap")
    };
}

// A line for the journal per value there is none of.
function faultsOf(settings) {
    const wrong = [];
    for (const layer of [settings.userValues, settings.nixValues]) {
        for (const key of Object.keys(values)) {
            if (layer[key] !== undefined && !isValid(key, layer[key]))
                wrong.push(`${key} is ${JSON.stringify(layer[key])}, not one of ${values[key].join(", ")}; it counts as not set`);
        }
    }
    return wrong;
}

function isTall(screen) {
    return screen.height > screen.width;
}

// The setting that arranges a screen of this format.
function settingOf(screen) {
    return isTall(screen) ? "tilingTall" : "tilingWide";
}

// The other arrangement the shortcut switches to, or "" where windows float.
function otherOf(key, value) {
    const pair = values[key].slice(0, 2);
    return pair.includes(value) ? pair.find(other => other !== value) : "";
}

function entry(key, value, chosen) {
    return `${key}${chosen ? "[$i]" : ""}=${value}`;
}

// Whether a screen's name can stand in the file, where a comma, a colon or a line break starts something new.
function isPlain(name) {
    return /^[\w.-]+$/.test(name);
}

// The tall screens by name, then an entry without a name for every other screen, also one that comes later.
function layoutsOf(screens, choices) {
    const tall = screens.filter(screen => isTall(screen) && isPlain(screen.name)).map(screen => `${screen.name}:${layouts[choices.tall.value]}`);
    return [...tall, `:${layouts[choices.wide.value]}`].join(",");
}

// The kwinrc for these screens; `gaps` holds the px of each gap but "none".
function textOf(screens, choices, gaps) {
    const { tiling, wide, tall, gap } = choices;
    return [
        ...header,
        "[Plugins]",
        ...(tiling.value === "system" ? [] : [entry(`${script}Enabled`, tiling.value === "on", tiling.chosen)]),
        "",
        "[Script-krohnkite]",
        entry(layoutKey, layoutsOf(screens, choices), wide.chosen || tall.chosen),
        ...gapKeys.map(key => entry(key, gaps[gap.value] ?? 0, gap.chosen)),
        ""
    ].join("\n");
}

// The layout a kwinrc of ours gives a screen: the first entry with its name or without one, as Krohnkite looks it up.
function layoutIn(text, name) {
    const line = text.split("\n").find(line => line.startsWith(layoutKey)) ?? "";
    const entries = line.slice(line.indexOf("=") + 1).split(",").map(part => part.split(":"));
    return entries.find(([output]) => output === name || output === "")?.[1];
}

function withoutLayouts(text) {
    return text.split("\n").map(line => line.startsWith(layoutKey) ? line.split("=")[0] : line).join("\n");
}

// Whether two such files come to the same for the screens there are, so that a screen that went writes nothing.
function same(first, second, screens) {
    return withoutLayouts(first) === withoutLayouts(second) && screens.every(screen => layoutIn(first, screen.name) === layoutIn(second, screen.name));
}
