.pragma library

// The tiles of the side panel's "steuerung" as pure functions, for the panel and the settings app alike: which areas
// there are, in the order of the grid, and which of them the user made wide (settings.json's `panelWide`, a list of keys).

// An area's key in `panelWide`, and the name and Rekta icon on its tile.
const areas = [
    { key: "sound", name: "ton", glyph: "speaker" },
    { key: "network", name: "netz", glyph: "wireless" },
    { key: "bluetooth", name: "bluetooth", glyph: "bluetooth" },
    { key: "doNotDisturb", name: "nicht stören", glyph: "bell" },
    { key: "battery", name: "akku", glyph: "battery" },
    { key: "session", name: "sitzung", glyph: "user" }
];

// The side panel's width in px, from the tokens: two and a half tile units and a gap, with space-m on either side.
function panelWidth(tokens) {
    return 2.5 * tokens.tileUnit + tokens.spaceS + 2 * tokens.spaceM;
}

// The sizes a tile takes in tile units, with the words of the Start's tiles of one and two units.
const sizes = [
    { name: "klein", columns: 1 },
    { name: "breit", columns: 2 }
];

// Names the list does not hold count for nothing; so does a value that is no list.
function isWide(wide, key) {
    return Array.isArray(wide) && wide.includes(key);
}

function columnsOf(wide, key) {
    return isWide(wide, key) ? sizes[1].columns : sizes[0].columns;
}

// The list with `key` made `columns` wide; every other entry stays, those of areas this version does not know too.
function sized(wide, key, columns) {
    const others = (Array.isArray(wide) ? wide : []).filter(entry => entry !== key);
    return columns === sizes[1].columns ? [...others, key] : others;
}

// Whether two lists make the same tiles wide.
function same(first, second) {
    return areas.every(area => isWide(first, area.key) === isWide(second, area.key));
}

// Has the settings (a Layers) keep `area`'s tile `columns` wide and every other tile as the file has it; whether it was written.
function write(settings, area, columns) {
    return settings.set("panelWide", sized(settings.value("panelWide"), area, columns));
}
