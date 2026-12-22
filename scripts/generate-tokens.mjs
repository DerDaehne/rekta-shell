#!/usr/bin/env node
// Writes shell/Rekta/Tokens.qml and shell/Rekta/IconData.js from Rekta Design's dist (rekta.tokens.json, rekta.icons.json).
//   node scripts/generate-tokens.mjs <rekta-design dist dir> <shell dir>          write the files
//   node scripts/generate-tokens.mjs <rekta-design dist dir> <shell dir> --check  fail if one differs
// Every value comes from Rekta Design; the product's own choices are the tile unit and the
// accents of the picture sky, which it holds to Rekta's accent rules with Rekta's own rekta.color.js.
import { readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

// The tokens list CSS font stacks; on Linux the fontconfig generic picks the monospace face.
const FONT_MONO = 'monospace';
// Rekta lets the product choose the tile unit, below and from 2560px (platforms.md:112); the product uses one value for
// every width.
const PRODUCT_SIZES = { 'tile-unit': 170, 'tile-unit-ultrawide': 170 };
// The accents the picture sky brings, the product's own and not Rekta's named set (colour.md:346–356): rose, the
// default, and himmel, each an accent with the text on it for light, dark and their contrast sets (colour.md:362–367).
const SKY_ACCENTS = {
	rose: {
		light: { accent: '#714d4b', 'on-accent': '#faf8f4' },
		dark: { accent: '#bb9390', 'on-accent': '#1b1916' },
		'light-contrast': { accent: '#6f4c4a', 'on-accent': '#faf8f4' },
		'dark-contrast': { accent: '#efc5c2', 'on-accent': '#1b1916' },
	},
	himmel: {
		light: { accent: '#7b8892', 'on-accent': '#1f1a14' },
		dark: { accent: '#97a5af', 'on-accent': '#1b1916' },
		'light-contrast': { accent: '#49565f', 'on-accent': '#faf8f4' },
		'dark-contrast': { accent: '#99a7b1', 'on-accent': '#1b1916' },
	},
};

// Documentation, not values: descriptions, the hooks (runtime custom properties of the web stylesheet) and the list of
// deprecated aliases (their values stay in their own groups).
// ponytail: the fixed measures are kept by hand in Geometry.qml, each citing its rule; read them from here once
// Geometry.qml moves onto them.
const SKIPPED_GROUPS = new Set(['name', 'version', 'units', 'descriptions', 'hooks', 'deprecated', 'fixed']);

// QML reads a property named on<Capital> as a signal handler, so such tokens need another QML name.
const QML_NAMES = { 'on-accent': 'textOnAccent' };

// Under reduced transparency a colour takes another's value in every theme: glass becomes the ground (colour.md, "More
// contrast, less transparency"; platforms.md:82).
const REDUCED_TRANSPARENCY = { glass: 'bg' };

// A colour Rekta gives as another's in every theme, so it follows a product's value for that one: the focus ring is the
// accent (colour.md, "Focus, hover, disabled").
const FOLLOWS = { focus: 'accent' };

// The product's slot, ink until the product sets an accent with the text on it (colour.md:18–21): Tokens.accentPairs.
const PRODUCT_SLOT = ['accent', 'on-accent'];

// The black ground and dusk take the pair of the theme below them (colour.md:356–357): dusk-black-contrast that of
// dark-contrast.
const pairOf = (theme) => theme.replace(/^dusk-/, '').replace(/^black/, 'dark');

function camel(name) {
	const qmlName = QML_NAMES[name] ?? name.replace(/-([a-z0-9])/g, (_, c) => c.toUpperCase());
	if (/^on[A-Z_]/.test(qmlName)) throw new Error(`${name}: QML would read ${qmlName} as a signal handler; add it to QML_NAMES`);
	return qmlName;
}

// Rekta writes translucent colours as #rrggbbaa; Qt reads eight hex digits as #aarrggbb.
function qtColour(hex) {
	if (!/^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(hex)) throw new Error(`not a colour: ${hex}`);
	return hex.length === 9 ? `#${hex.slice(7)}${hex.slice(1, 7)}` : hex;
}

// A CSS cubic-bezier [x1, y1, x2, y2] as a Qt bezierCurve, which ends with its end point (1, 1).
function qtBezier(curve) {
	if (!Array.isArray(curve) || curve.length !== 4 || !curve.every(Number.isFinite)) {
		throw new Error(`not a cubic-bezier: ${JSON.stringify(curve)}`);
	}
	return `[${[...curve, 1, 1].join(', ')}]`;
}

function number(value, name) {
	if (!Number.isFinite(value)) throw new Error(`${name}: expected a number, got ${JSON.stringify(value)}`);
	return String(value);
}

function isFluid(value) {
	return value !== null && typeof value === 'object' && ['min', 'max', 'viewport'].every((k) => Number.isFinite(value[k]));
}

const property = (type, name, value) => `    readonly property ${type} ${camel(name)}: ${value}`;

// One typed component per kind of mode, so tools and readers know the members of Tokens.color and friends.
function modeComponent(type, qmlType, modes) {
	const [first, ...others] = Object.values(modes);
	const names = Object.keys(first);
	for (const other of others) {
		if (Object.keys(other).join() !== names.join()) throw new Error(`${type}: the modes do not share the same tokens`);
	}
	return [`    component ${type}: QtObject {`, ...names.map((name) => `        required property ${qmlType} ${camel(name)}`), '    }'];
}

function modeInstance(type, mode, values, format) {
	const lines = Object.entries(values).map(([name, value]) => `        ${camel(name)}: ${format(value, name, mode)}`);
	return [`    readonly property ${type} ${camel(mode)}: ${type} {`, ...lines, '    }'];
}

// A theme's colour; one that follows another is bound to it, the product's slot takes the product's pair for the theme
// while it sets one, one that changes under reduced transparency names the colour it takes then.
function colour(hex, name, theme) {
	if (FOLLOWS[name]) return camel(FOLLOWS[name]);
	if (PRODUCT_SLOT.includes(name)) return `tokens.accentPairs ? tokens.accentPairs.${camel(theme)}.${camel(name)} : "${qtColour(hex)}"`;
	const reduced = REDUCED_TRANSPARENCY[name];
	if (reduced === undefined) return `"${qtColour(hex)}"`;
	return `tokens.reducedTransparency ? ${camel(reduced)} : "${qtColour(hex)}"`;
}

// The design's typeface is the first name of the family; the names after it are the web profile's fallbacks.
function firstFamily(names) {
	if (!Array.isArray(names) || typeof names[0] !== 'string') throw new Error(`font-sans: expected a list of family names, got ${JSON.stringify(names)}`);
	return names[0];
}

// The shell sets no typeface or metrics of its own, so a design without them is no design to follow.
const REQUIRED_TYPOGRAPHY = ['font-sans', 'font-ascent', 'font-descent'];

function typography(entries) {
	for (const name of REQUIRED_TYPOGRAPHY) {
		if (!(name in entries)) throw new Error(`typography: ${name} is missing`);
	}
	return Object.entries(entries).map(([name, value]) => {
		if (name === 'font-sans') return property('string', name, JSON.stringify(firstFamily(value)));
		if (name === 'font-mono') return property('string', name, JSON.stringify(FONT_MONO));
		if (name === 'font-ascent' || name === 'font-descent') return property('real', name, number(value, name));
		if (name.startsWith('font-weight-')) return property('int', name, number(value, name));
		if (name.startsWith('line-height-')) return property('real', name, number(value, name));
		if (name === 'pivot-scale') return property('real', name, number(value, name));
		if (name.startsWith('font-size-') && isFluid(value)) {
			return property('var', name, `({ min: ${value.min}, max: ${value.max}, viewport: ${value.viewport} })`);
		}
		if (name.startsWith('font-size-')) return property('real', name, number(value, name));
		throw new Error(`typography: no mapping for ${name}`);
	});
}

function motion(entries) {
	return Object.entries(entries).map(([name, value]) => {
		if (name.startsWith('duration-')) return property('int', name, `reducedMotion ? 0 : ${number(value, name)}`);
		if (/(^|-)ease-/.test(name)) return property('var', name, qtBezier(value));
		return property('real', name, number(value, name));
	});
}

function numbers(group, entries) {
	return Object.entries(entries).map(([name, value]) => {
		const own = group === 'size' ? PRODUCT_SIZES[name] : undefined;
		return property('real', name, own ?? number(value, `${group}.${name}`));
	});
}

// The sound family's recipe (sound.md, "The tone"): its single values, and the situations of its factors on the level.
const SOUND_VALUES = ['base', 'peak', 'floor', 'attack', 'decay', 'longest'];
const SOUND_SITUATIONS = ['calm', 'music', 'call', 'do-not-disturb', 'full-screen', 'locked'];

// The recipe as Rekta writes it, once every part of it is a known one.
function sound(recipe) {
	expectModes('sound', recipe, [...SOUND_VALUES, 'partials', 'figures', 'silence']);
	for (const name of SOUND_VALUES) number(recipe[name], `sound.${name}`);
	expectNumberPairs('sound.partials', recipe.partials);
	for (const [event, figure] of Object.entries(recipe.figures)) {
		expectModes(`sound.figures.${event}`, figure, ['reason', 'notes']);
		expectNumberPairs(`sound.figures.${event}`, figure.notes);
	}
	for (const [event, factors] of Object.entries(recipe.silence)) {
		expectModes(`sound.silence.${event}`, factors, SOUND_SITUATIONS);
		for (const [situation, factor] of Object.entries(factors)) number(factor, `sound.silence.${event}.${situation}`);
	}
	return property('var', 'sound', `(${JSON.stringify(recipe)})`);
}

function expectNumberPairs(name, pairs) {
	const isPair = (pair) => Array.isArray(pair) && pair.length === 2 && pair.every(Number.isFinite);
	if (!Array.isArray(pairs) || !pairs.every(isPair)) throw new Error(`${name}: expected pairs of numbers, got ${JSON.stringify(pairs)}`);
}

// The bindings below switch between exactly these modes; a new mode needs a new binding.
function expectModes(group, modes, names) {
	const actual = Object.keys(modes).sort().join(', ');
	if (actual !== [...names].sort().join(', ')) throw new Error(`${group}: expected ${names.join(', ')}, got ${actual}`);
}

const KNOWN_GROUPS = ['themes', 'accents', 'densities', 'typography', 'spacing', 'radius', 'size', 'motion', 'timing', 'layer', 'breakpoint', 'window', 'sound'];
// black and black-contrast: the dark ones on the black ground (colour.md, "The black ground"); the dusk-* sets: dusk, a
// theme the person picks, over light, dark and the black ground (colour.md, "Dusk").
const DUSK = ['dusk-light', 'dusk-dark', 'dusk-light-contrast', 'dusk-dark-contrast', 'dusk-black', 'dusk-black-contrast'];
const THEMES = ['light', 'dark', 'light-contrast', 'dark-contrast', 'black', 'black-contrast', ...DUSK];

function expectKnownGroups(tokens) {
	const unknown = Object.keys(tokens).filter((g) => !SKIPPED_GROUPS.has(g) && !KNOWN_GROUPS.includes(g));
	if (unknown.length) throw new Error(`no mapping for token group(s): ${unknown.join(', ')}`);
	expectModes('themes', tokens.themes, THEMES);
	expectModes('densities', tokens.densities, ['comfortable', 'compact']);
	const lost = Object.entries(REDUCED_TRANSPARENCY).flat().filter((name) => !(name in tokens.themes.light));
	if (lost.length) throw new Error(`reduced transparency: no colour ${lost.join(', ')} in the themes`);
	const slotless = PRODUCT_SLOT.filter((name) => !(name in tokens.themes.light));
	if (slotless.length) throw new Error(`the product's accent: no colour ${slotless.join(', ')} in the themes`);
	for (const [theme, colours] of Object.entries(tokens.themes)) {
		for (const [name, other] of Object.entries(FOLLOWS)) {
			if (colours[name] !== colours[other]) throw new Error(`${theme}: ${name} is no longer ${other}`);
		}
	}
}

function inputs(tokens) {
	return [
		`// Generated by scripts/generate-tokens.mjs from ${tokens.name} ${tokens.version}. Do not edit.`,
		'pragma Singleton',
		'import QtQuick',
		'',
		'QtObject {',
		'    id: tokens',
		'',
		'    // Inputs: set from the preferences (theme, ground, dusk, more contrast, reduced transparency, density, reduced motion).',
		'    property string theme: "light"',
		'    // "black" puts the dark theme on the black ground; the light theme keeps its own.',
		'    property string ground: "normal"',
		"    // Dusk lays its sets over the theme: its light variant over light, its dark one over dark and the black ground.",
		'    property bool dusk: false',
		'    property bool moreContrast: false',
		'    property bool reducedTransparency: false',
		'    property string density: "compact"',
		'    property bool reducedMotion: false',
		"    // The accent the product sets, a pair per colour set as accents and skyAccents hold them; null keeps the themes' ink.",
		'    property var accentPairs: null',
	];
}

// The set in use of one family, named by `name`: light or dark as the theme says, the black ground under dark alone, each
// with its contrast set under more contrast.
function inUse(name) {
	const set = (base) => `(moreContrast ? ${name(`${base}-contrast`)} : ${name(base)})`;
	return `theme !== "dark" ? ${set('light')} : ground === "black" ? ${set('black')} : ${set('dark')}`;
}

function modes(tokens) {
	const densityKeys = Object.keys(tokens.densities.compact);
	return [
		...modeComponent('Colours', 'color', tokens.themes),
		...Object.entries(tokens.themes).flatMap(([theme, colours]) => modeInstance('Colours', theme, colours, colour)),
		`    readonly property Colours color: dusk ? (${inUse((set) => camel(`dusk-${set}`))}) : ${inUse(camel)}`,
		...accents(tokens.accents),
		"    // The accents of the picture sky, the product's own (colour.md:344–372).",
		...accentSets('skyAccents', skyAccents()),
		'',
		...modeComponent('Density', 'int', tokens.densities),
		...Object.entries(tokens.densities).flatMap(([density, values]) => modeInstance('Density', density, values, number)),
		'    readonly property Density currentDensity: density === "comfortable" ? comfortable : compact',
		...densityKeys.map((name) => property('int', name, `currentDensity.${camel(name)}`)),
	];
}

// The named accents: per theme an accent and the text on it. The themes' own accent is ink.
function accents(entries) {
	const named = Object.entries(entries).map(([name, { description, ...themes }]) => {
		expectModes(`accents.${name}`, themes, THEMES);
		return [name, themes];
	});
	return accentSets('accents', Object.fromEntries(named));
}

// Accents by name, each with an accent and the text on it per theme.
function accentSets(property, sets) {
	const lines = Object.entries(sets).map(([name, themes]) => {
		const pairs = Object.entries(themes).map(([theme, pair]) => {
			const colours = Object.entries(pair).map(([key, hex]) => `${camel(key)}: "${qtColour(hex)}"`);
			return `${camel(theme)}: { ${colours.join(', ')} }`;
		});
		return `        ${JSON.stringify(name)}: { ${pairs.join(', ')} }`;
	});
	return [`    readonly property var ${property}: ({`, lines.join(',\n'), '    })'];
}

// The accents of the picture sky with a pair for every theme.
function skyAccents() {
	const everyTheme = (pairs) => Object.fromEntries(THEMES.map((theme) => [theme, pairs[pairOf(theme)]]));
	return Object.fromEntries(Object.entries(SKY_ACCENTS).map(([name, pairs]) => [name, everyTheme(pairs)]));
}

// Each pair held to Rekta's accent rules in every theme it shows in, the black ground and dusk included, as Rekta's
// --check-product does (colour.md:352–355): 3:1 on bg and surface, the text on it at the theme's text contrast, apart
// from status. `color` is Rekta's rekta.color.js.
export function expectAccentRules(accents, themes, color) {
	for (const [name, pairs] of Object.entries(accents)) {
		for (const [theme, colours] of Object.entries(themes)) {
			const pair = pairs[pairOf(theme)];
			const { problems } = color.accentCheck(pair.accent, pair['on-accent'], colours, color.TEXT[pairOf(theme)]);
			if (!problems.length) continue;
			const error = new Error(`the accent ${name} of sky in ${theme}: ${problems.join('; ')}`);
			throw Object.assign(error, { remedy: "Take its pairs from Rekta's colour.md, \"A picture's accents\"." });
		}
	}
}

function scalars(tokens) {
	return [
		...typography(tokens.typography),
		'',
		...numbers('spacing', tokens.spacing),
		...numbers('radius', tokens.radius),
		...numbers('size', tokens.size),
		'',
		...motion(tokens.motion),
		...Object.entries(tokens.timing).map(([name, v]) => property('int', name, number(v, `timing.${name}`))),
		'',
		...numbers('layer', tokens.layer),
		...numbers('breakpoint', tokens.breakpoint),
		...numbers('window', tokens.window),
		'',
		sound(tokens.sound),
	];
}

function helpers(tokens) {
	const motionDurations = Object.keys(tokens.motion).filter((n) => n.startsWith('duration-')).map(camel);
	const timingDurations = Object.keys(tokens.timing).map(camel);
	return [
		`    readonly property var motionDurations: ${JSON.stringify(motionDurations)}`,
		`    readonly property var timingDurations: ${JSON.stringify(timingDurations)}`,
		'',
		'    // A fluid size {min, max, viewport} at the width of the box that hosts the text; a plain number stays.',
		'    function fluid(size, width) {',
		'        if (typeof size === "number")',
		'            return size;',
		'        return Math.min(size.max, Math.max(size.min, size.viewport * width));',
		'    }',
		'}',
	];
}

function render(tokens) {
	expectKnownGroups(tokens);
	return [...inputs(tokens), '', ...modes(tokens), '', ...scalars(tokens), '', ...helpers(tokens), ''].join('\n');
}

// Two tokens must never land on one QML name (e.g. a motion and a timing duration).
function expectUniqueNames(qml) {
	const names = [...qml.matchAll(/^    (?:readonly )?property \S+ (\w+):/gm)].map((m) => m[1]);
	const twice = names.filter((n, i) => names.indexOf(n) !== i);
	if (twice.length) throw new Error(`tokens collide on: ${[...new Set(twice)].join(', ')}`);
	return qml;
}

// A circle as two SVG arcs, so every icon shape is path data for QML's PathSvg.
function circlePath({ cx, cy, r }) {
	const [x, y, radius] = [cx, cy, r].map(Number);
	if (![x, y, radius].every(Number.isFinite)) throw new Error(`not a circle: ${JSON.stringify({ cx, cy, r })}`);
	return `M${x - radius} ${y}a${radius} ${radius} 0 1 0 ${2 * radius} 0a${radius} ${radius} 0 1 0 ${-2 * radius} 0z`;
}

const NUMBER = String.raw`-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?`;
const LEADING_RELATIVE_MOVE = new RegExp(`^\\s*m\\s*(${NUMBER})[\\s,]*(${NUMBER})`);

// SVG reads a path's leading relative moveto as absolute, with its further pairs as relative linetos. Joined after
// another shape it would move relative to that shape, so it is written out absolute.
function absoluteStart(d) {
	const match = LEADING_RELATIVE_MOVE.exec(d);
	if (!match) return d;
	const rest = d.slice(match[0].length);
	const impliedLines = /^[\s,]*[-.\d]/.test(rest);
	return `M${match[1]} ${match[2]}${impliedLines ? ' l' : ''}${rest}`;
}

function shapePath({ tag, attrs }) {
	if (tag === 'path') return absoluteStart(attrs.d);
	if (tag === 'circle') return circlePath(attrs);
	throw new Error(`no mapping for icon shape <${tag}>`);
}

const isSolid = ({ attrs }) => attrs.fill !== undefined && attrs.fill !== 'none';

// The attributes each shape may carry; anything else (a transform, its own stroke width) would vanish silently.
const SHAPE_ATTRIBUTES = { path: ['d', 'fill', 'stroke'], circle: ['cx', 'cy', 'r', 'fill', 'stroke'] };
// The caps and joins Icon.qml knows how to draw.
const LINE_CAPS = ['butt', 'square', 'round'];
const LINE_JOINS = ['miter', 'bevel', 'round'];

function expectKnownShapes(icon, shapes) {
	for (const { tag, attrs } of shapes) {
		if (!SHAPE_ATTRIBUTES[tag]) throw new Error(`no mapping for icon shape <${tag}>`);
		const unknown = Object.keys(attrs).filter((name) => !SHAPE_ATTRIBUTES[tag].includes(name));
		if (unknown.length) throw new Error(`${icon}: no mapping for <${tag}> attribute(s) ${unknown.join(', ')}`);
	}
}

function expectKnownLines(set) {
	if (!LINE_CAPS.includes(set.lineCap)) throw new Error(`no mapping for line cap ${set.lineCap}`);
	if (!LINE_JOINS.includes(set.lineJoin)) throw new Error(`no mapping for line join ${set.lineJoin}`);
}

// Every icon as two path strings: its outlines (stroked) and its solid shapes (filled).
function renderIcons(set) {
	expectKnownLines(set);
	const entries = Object.entries(set.icons).map(([name, shapes]) => {
		expectKnownShapes(name, shapes);
		const stroke = shapes.filter((s) => !isSolid(s)).map(shapePath).join(' ');
		const fill = shapes.filter(isSolid).map(shapePath).join(' ');
		return `    ${JSON.stringify(name)}: { stroke: ${JSON.stringify(stroke)}, fill: ${JSON.stringify(fill)} }`;
	});
	return [
		`// Generated by scripts/generate-tokens.mjs from ${set.name} ${set.version}. Do not edit.`,
		'.pragma library',
		'',
		`var grid = ${set.grid};`,
		`var strokeWidth = ${set.strokeWidth};`,
		`var lineCap = ${JSON.stringify(set.lineCap)};`,
		`var lineJoin = ${JSON.stringify(set.lineJoin)};`,
		'var icons = {',
		entries.join(',\n'),
		'};',
		'',
	].join('\n');
}

// Every generated file with its content, rendered from the dist; throws on anything it cannot map and on an accent of
// the product's that breaks Rekta's rules.
async function renderAll(distDir) {
	const read = (name) => JSON.parse(readFileSync(join(distDir, name), 'utf8'));
	const tokens = read('rekta.tokens.json');
	const qml = expectUniqueNames(render(tokens));
	expectAccentRules(SKY_ACCENTS, tokens.themes, await import(pathToFileURL(join(distDir, 'rekta.color.js')).href));
	return {
		source: `${tokens.name} ${tokens.version}`,
		files: { 'Tokens.qml': qml, 'IconData.js': renderIcons(read('rekta.icons.json')) },
	};
}

async function main([distDir, shellDir, flag]) {
	if (!distDir || !shellDir || (flag && flag !== '--check')) {
		console.error('usage: generate-tokens.mjs <rekta-design dist dir> <shell dir> [--check]');
		return 2;
	}
	let generated;
	try {
		generated = await renderAll(distDir);
	} catch (error) {
		console.error(`generate-tokens: ${error.message}. ${error.remedy ?? 'Map the new tokens in scripts/generate-tokens.mjs.'}`);
		return 1;
	}
	const target = (name) => join(shellDir, 'Rekta', name);
	if (flag !== '--check') {
		for (const [name, content] of Object.entries(generated.files)) writeFileSync(target(name), content);
		return 0;
	}
	const drifted = Object.entries(generated.files).filter(([name, content]) => readOrEmpty(target(name)) !== content);
	for (const [name] of drifted) {
		console.error(`${target(name)} differs from ${generated.source}. Regenerate it with: nix run .#tokens`);
	}
	return drifted.length ? 1 : 0;
}

// A missing file reads as empty, which is drift too.
function readOrEmpty(path) {
	try {
		return readFileSync(path, 'utf8');
	} catch {
		return '';
	}
}

// Only when run: the tests import expectAccentRules.
if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) process.exitCode = await main(process.argv.slice(2));
