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

// What a person reads for each arrangement.
const words = {
    left: "eins groß links",
    columns: "alle nebeneinander",
    top: "eins groß oben",
    halves: "immer halbieren",
    free: "nicht kacheln"
};
const notInstalled = "kacheln ist nicht installiert";

const layouts = { left: "tile", columns: "columns", top: "stacked", halves: "binarytree", free: "floating" };
const gapNames = { between: "screenGapBetween", left: "screenGapLeft", right: "screenGapRight", top: "screenGapTop", bottom: "screenGapBottom" };
const gapKeys = Object.values(gapNames);
// The id KWin knows the script by.
const script = "krohnkite";
// Where it lies on the data path.
const scriptFile = `kwin/scripts/${script}/metadata.json`;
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

// The two arrangements the shortcut switches between.
function pairOf(key) {
    return values[key].slice(0, 2);
}

// The other arrangement the shortcut switches to, or "" where windows float.
function otherOf(key, value) {
    const pair = pairOf(key);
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

// The layouts in the script's own order, which is also the number each may be given by.
const layoutNames = ["tile", "monocle", "threecolumn", "spiral", "quarter", "stacked", "columns", "spread", "floating", "stair", "binarytree", "cascade"];

// What a kwinrc that is not ours sets: whether windows tile (undefined where it does not say), the line of layouts and
// whether it sets a gap. `read(key, group)` gives a key's text, undefined where the file has none.
function foundIn(read) {
    return {
        enabled: read(`${script}Enabled`, "Plugins"),
        layouts: read(layoutKey, "Script-krohnkite"),
        gap: gapKeys.some(key => read(key, "Script-krohnkite") !== undefined)
    };
}

// The px of each gap but "none", from the tokens.
function gapsOf(tokens) {
    return { narrow: tokens.spaceS, wide: tokens.spaceM };
}

// The px of every gap, {between, left, right, top, bottom}, each from the first of `reads` that sets it, else `preset`: the
// script takes each on its own. A `read(key, group)` gives a key's text, undefined where its file has none.
function gapsIn(reads, preset) {
    const textOf = key => reads.map(read => read(key, "Script-krohnkite")).find(text => text !== undefined) ?? preset;
    return Object.entries(gapNames).reduce((gaps, [side, key]) => Object.assign(gaps, { [side]: parseInt(textOf(key)) || 0 }), {});
}

// The layout a name or number stands for, undefined where the script knows none: it takes either case and an ending "layout".
function knownLayout(name) {
    const number = parseInt(name);
    if (!isNaN(number))
        return layoutNames[number];
    const lower = name.toLowerCase();
    return layoutNames.find(layout => layout === lower || `${layout}layout` === lower);
}

// The entries of a line of layouts: "output:layout", with the activity and the desktop between them where it names those.
function entriesOf(line) {
    return line.split(",").map(entry => entry.trim().split(":")).filter(parts => parts.length >= 2 && parts.length <= 4).map(parts => ({
        output: parts[0],
        everywhere: parts.slice(1, -1).every(part => part === ""),
        name: parts[parts.length - 1]
    }));
}

// The names in a line of layouts that the script does not know, each with the layout that holds instead: the first other
// entry for that output, else the script's first layout.
function unknownLayouts(line) {
    const entries = entriesOf(line);
    const known = entries.filter(entry => entry.everywhere && knownLayout(entry.name) !== undefined);
    return entries.filter(entry => knownLayout(entry.name) === undefined).map(entry => {
        const instead = known.find(other => other.output === entry.output || other.output === "");
        return { name: entry.name, instead: instead ? knownLayout(instead.name) : layoutNames[0] };
    });
}

// The value of tilingWide or tilingTall that stands for a layout, undefined for one there is no word for.
function valueOf(layout) {
    return Object.keys(layouts).find(value => layouts[value] === layout);
}

// The value for what a line of layouts gives every screen it does not name, "" where it is a layout there is no word for.
function generalValue(line) {
    const entry = entriesOf(line).find(entry => entry.everywhere && entry.output === "" && knownLayout(entry.name) !== undefined);
    return valueOf(entry ? knownLayout(entry.name) : layoutNames[0]) ?? "";
}
