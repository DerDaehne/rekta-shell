// Regression tests for scripts/generate-tokens.mjs: tokens it cannot map stop it instead of vanishing silently.
//   REKTA_DESIGN_DIST=<rekta-design dist dir> node --test scripts/generate-tokens.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const generator = join(dirname(fileURLToPath(import.meta.url)), 'generate-tokens.mjs');
const dist = process.env.REKTA_DESIGN_DIST;
assert.ok(dist, 'REKTA_DESIGN_DIST must point at Rekta Design dist/');
const originalTokens = JSON.parse(readFileSync(join(dist, 'rekta.tokens.json'), 'utf8'));
const originalIcons = JSON.parse(readFileSync(join(dist, 'rekta.icons.json'), 'utf8'));

// Runs the generator on changed copies of the tokens and icons; returns its exit status, error output and files.
function generate(change) {
	const dir = mkdtempSync(join(tmpdir(), 'generate-tokens-'));
	try {
		const tokens = structuredClone(originalTokens);
		const icons = structuredClone(originalIcons);
		change(tokens, icons);
		writeFileSync(join(dir, 'rekta.tokens.json'), JSON.stringify(tokens));
		writeFileSync(join(dir, 'rekta.icons.json'), JSON.stringify(icons));
		copyFileSync(join(dist, 'rekta.color.js'), join(dir, 'rekta.color.js'));
		const rekta = join(dir, 'shell', 'Rekta');
		mkdirSync(rekta, { recursive: true });
		const run = spawnSync(process.execPath, [generator, dir, join(dir, 'shell')], { encoding: 'utf8' });
		const file = (name) => (run.status === 0 ? readFileSync(join(rekta, name), 'utf8') : '');
		return { status: run.status, stderr: run.stderr, tokens: file('Tokens.qml'), icons: file('IconData.js') };
	} finally {
		rmSync(dir, { recursive: true, force: true });
	}
}

// Rekta's #rrggbbaa as Qt's #aarrggbb.
function qtColour(hex) {
	return hex.length === 9 ? `#${hex.slice(7)}${hex.slice(1, 7)}` : hex;
}

const THEMES = ['light', 'dark', 'light-contrast', 'dark-contrast', 'black', 'black-contrast', 'dusk-light', 'dusk-dark', 'dusk-light-contrast', 'dusk-dark-contrast', 'dusk-black', 'dusk-black-contrast'];
const THEME_LIST = THEMES.join(', ');

function assertRefused(change, message) {
	const { status, stderr } = generate(change);
	assert.equal(status, 1);
	assert.match(stderr, message);
}

test('the unchanged tokens and icons generate the module', () => {
	const { status, tokens, icons } = generate(() => {});
	assert.equal(status, 0);
	assert.match(tokens, /pragma Singleton/);
	assert.match(icons, /\.pragma library/);
});

test('a new token group stops the generator', () => {
	assertRefused((t) => (t.elevation = { 'shadow-s': 2 }), /no mapping for token group\(s\): elevation/);
});

test('a new kind of typography token stops the generator', () => {
	assertRefused((t) => (t.typography['letter-spacing-kicker'] = 0.02), /typography: no mapping for letter-spacing-kicker/);
});

test('a theme beyond light, dark, black, dusk and their contrast sets stops the generator', () => {
	assertRefused((t) => (t.themes.sepia = t.themes.light), new RegExp(`themes: expected ${THEME_LIST}, got`));
});

test('a named accent without a pair for every theme stops the generator', () => {
	assertRefused((t) => delete t.accents.teal['dark-contrast'], new RegExp(`accents\\.teal: expected ${THEME_LIST}, got`));
	assertRefused((t) => delete t.accents.teal['dusk-black'], new RegExp(`accents\\.teal: expected ${THEME_LIST}, got`));
});

test('a named accent reaches the module with its pair for each theme', () => {
	const pair = { accent: '#123456', 'on-accent': '#ffffff' };
	const { tokens } = generate((t) => {
		t.accents.probe = { description: 'A probe.', ...Object.fromEntries(THEMES.map((theme) => [theme, pair])) };
	});
	assert.match(tokens, /"probe": \{ light: \{ accent: "#123456", textOnAccent: "#ffffff" \}, dark: .*, duskBlackContrast: \{ accent: "#123456", textOnAccent: "#ffffff" \} \}/);
});

test('the black ground takes the dark theme onto its own colours, with or without more contrast', () => {
	const { tokens } = generate(() => {});
	assert.match(tokens, /^    property string ground: "normal"$/m);
	assert.match(tokens, /^    readonly property Colours color: dusk \? \(.*\) : theme !== "dark" \? \(moreContrast \? lightContrast : light\) : ground === "black" \? \(moreContrast \? blackContrast : black\) : \(moreContrast \? darkContrast : dark\)$/m);
	for (const [name, theme] of [['black', 'black'], ['blackContrast', 'black-contrast']]) {
		const block = tokens.match(new RegExp(`^    readonly property Colours ${name}: Colours \\{\\n([^}]*)\\n    \\}`, 'm'));
		assert.ok(block, name);
		assert.match(block[1], new RegExp(`^        bg: "${originalTokens.themes[theme].bg}"$`, 'm'));
	}
});

test('dusk reaches the module as sets of its own over light, dark and the black ground, and the colours in use take them while dusk is on', () => {
	const { tokens } = generate(() => {});
	for (const [name, theme] of [['duskLight', 'dusk-light'], ['duskDark', 'dusk-dark'], ['duskLightContrast', 'dusk-light-contrast'], ['duskDarkContrast', 'dusk-dark-contrast'], ['duskBlack', 'dusk-black'], ['duskBlackContrast', 'dusk-black-contrast']]) {
		const block = tokens.match(new RegExp(`^    readonly property Colours ${name}: Colours \\{\\n([^}]*)\\n    \\}`, 'm'));
		assert.ok(block, name);
		assert.match(block[1], new RegExp(`^        textContrastHigh: "${originalTokens.themes[theme]['text-contrast-high']}"$`, 'm'), name);
	}
	assert.match(tokens, /^    property bool dusk: false$/m);
	assert.match(tokens, /^    readonly property Colours color: dusk \? \(theme !== "dark" \? \(moreContrast \? duskLightContrast : duskLight\) : ground === "black" \? \(moreContrast \? duskBlackContrast : duskBlack\) : \(moreContrast \? duskDarkContrast : duskDark\)\) : theme !== "dark" /m);
});

test('the focus ring is the accent of its theme, so it follows an accent the product sets', () => {
	const { tokens } = generate(() => {});
	assert.equal([...tokens.matchAll(/^        focus: accent$/gm)].length, 12);
});

test('a focus ring that is no longer the accent stops the generator', () => {
	assertRefused((t) => (t.themes.dark.focus = '#178bff'), /dark: focus is no longer accent/);
});

test('a malformed accent colour stops the generator', () => {
	assertRefused((t) => (t.accents.teal.light.accent = 'teal'), /not a colour: teal/);
});

test('the typeface and its ascent and descent are the ones Rekta gives', () => {
	const { tokens } = generate((t) => {
		t.typography['font-sans'] = ['Example Sans', 'Arial', 'sans-serif'];
		t.typography['font-ascent'] = 1.5;
		t.typography['font-descent'] = 0.5;
	});
	assert.match(tokens, /property string fontSans: "Example Sans"\n/);
	assert.match(tokens, /property real fontAscent: 1\.5\n/);
	assert.match(tokens, /property real fontDescent: 0\.5\n/);
});

for (const name of ['font-sans', 'font-ascent', 'font-descent']) {
	test(`a design without ${name} stops the generator`, () => {
		assertRefused((t) => delete t.typography[name], new RegExp(`typography: ${name} is missing`));
	});
}

test('a typeface that is no list of family names stops the generator', () => {
	assertRefused((t) => (t.typography['font-sans'] = 'Figtree'), /font-sans: expected a list of family names/);
});

test('a third density stops the generator', () => {
	assertRefused((t) => (t.densities.spacious = t.densities.comfortable), /densities: expected comfortable, compact, got/);
});

test('themes with different tokens stop the generator', () => {
	assertRefused((t) => delete t.themes.dark.glass, /Colours: the modes do not share the same tokens/);
});

test('under reduced transparency glass takes the ground of every theme, and only glass', () => {
	const { tokens } = generate(() => {});
	const reduced = [...tokens.matchAll(/^        (\w+): tokens\.reducedTransparency \? (\w+) : "(#\w+)"$/gm)];
	assert.deepEqual(
		reduced.map(([, name, taken, colour]) => [name, taken, colour]),
		THEMES.map((theme) => ['glass', 'bg', qtColour(originalTokens.themes[theme].glass)]),
	);
	assert.match(tokens, /^    property bool reducedTransparency: false$/m);
});

test('themes without glass or without a ground stop the generator', () => {
	const withoutEither = (name) => (t) => {
		for (const theme of Object.values(t.themes)) delete theme[name];
	};
	assertRefused(withoutEither('glass'), /reduced transparency: no colour glass in the themes/);
	assertRefused(withoutEither('bg'), /reduced transparency: no colour bg in the themes/);
});

test('a malformed colour stops the generator', () => {
	assertRefused((t) => (t.themes.light.bg = 'white'), /not a colour: white/);
});

test('a malformed easing stops the generator', () => {
	assertRefused((t) => (t.motion['ease-in'] = [0, 0, 1]), /not a cubic-bezier/);
	assertRefused((t) => (t.motion['dots-ease-arrive'] = [0, 0, 1]), /not a cubic-bezier/);
});

test('a name QML reads as a signal handler stops the generator', () => {
	assertRefused((t) => {
		for (const theme of Object.values(t.themes)) theme['on-surface'] = '#000000';
	}, /on-surface: QML would read onSurface as a signal handler/);
});

test('two tokens on one QML name stop the generator', () => {
	assertRefused((t) => (t.timing['duration-short'] = 250), /tokens collide on: durationShort/);
});

test('a new kind of icon shape stops the generator', () => {
	assertRefused((_, icons) => icons.icons.check.push({ tag: 'rect', attrs: { x: '1', y: '1', width: '2', height: '2' } }), /no mapping for icon shape <rect>/);
});

test('a malformed circle stops the generator', () => {
	assertRefused((_, icons) => (icons.icons.clock[0].attrs.r = 'big'), /not a circle/);
});

test('a circle becomes two arcs of path data', () => {
	const { icons } = generate((_, set) => (set.icons.probe = [{ tag: 'circle', attrs: { cx: '10', cy: '10', r: '7' } }]));
	assert.match(icons, /"probe": \{ stroke: "M3 10a7 7 0 1 0 14 0a7 7 0 1 0 -14 0z", fill: "" \}/);
});

test('a leading relative move stays where it was drawn once it follows another shape', () => {
	const { icons } = generate((_, set) => {
		set.icons.probe = [{ tag: 'circle', attrs: { cx: '9', cy: '9', r: '5.5' } }, { tag: 'path', attrs: { d: 'm13 13 4 4' } }];
	});
	assert.match(icons, /"probe": \{ stroke: "M3\.5 9a[^"]*z M13 13 l 4 4"/);
});

test('solid shapes go into the fill path, outlines into the stroke path', () => {
	const { icons } = generate(() => {});
	assert.match(icons, /"theme": \{ stroke: "M4 10a6[^"]*z", fill: "M10 4a6 6 0 0 1 0 12z" \}/);
});

test('an icon attribute without a mapping stops the generator', () => {
	assertRefused((_, icons) => (icons.icons.close[0].attrs.transform = 'rotate(45)'), /close: no mapping for <path> attribute\(s\) transform/);
	assertRefused((_, icons) => (icons.icons.check[0].attrs['stroke-width'] = '2'), /check: no mapping for <path> attribute\(s\) stroke-width/);
});

test('a line cap or join the icon cannot draw stops the generator', () => {
	assertRefused((_, icons) => (icons.lineCap = 'triangle'), /no mapping for line cap triangle/);
	assertRefused((_, icons) => (icons.lineJoin = 'arcs'), /no mapping for line join arcs/);
});

test('the tile unit is the product value whatever Rekta gives', () => {
	const { tokens } = generate((t) => {
		t.size['tile-unit'] = 99;
		t.size['tile-unit-ultrawide'] = 99;
	});
	assert.match(tokens, /property real tileUnit: 170\n/);
	assert.match(tokens, /property real tileUnitUltrawide: 170\n/);
});

test('the two see-through window steps reach the module with the opacity Rekta gives', () => {
	const { tokens } = generate((t) => {
		t.window['window-translucent-slight'] = 0.77;
		t.window['window-translucent-strong'] = 0.55;
	});
	assert.match(tokens, /property real windowTranslucentSlight: 0\.77\n/);
	assert.match(tokens, /property real windowTranslucentStrong: 0\.55\n/);
});

const ROSE = { light: '#714d4b', dark: '#bb9390', lightContrast: '#6f4c4a', darkContrast: '#efc5c2' };

test('every colour set takes the accent the product sets, with the text on it, and keeps its ink without one', () => {
	const { tokens } = generate(() => {});
	const slots = [...tokens.matchAll(/^        (accent|textOnAccent): tokens\.accentPairs \? tokens\.accentPairs\.(\w+)\.(\w+) : "(#\w+)"$/gm)];
	const ink = (theme) => [originalTokens.themes[theme].accent, originalTokens.themes[theme]['on-accent']];
	assert.deepEqual(
		slots.map(([, name, set, key, colour]) => [name, set, key, colour]),
		THEMES.flatMap((theme) => {
			const set = theme.replace(/-([a-z])/g, (_, c) => c.toUpperCase());
			return [['accent', set, 'accent', ink(theme)[0]], ['textOnAccent', set, 'textOnAccent', ink(theme)[1]]];
		}),
	);
	assert.match(tokens, /^    property var accentPairs: null$/m);
});

test('the accents of sky reach the module, the black ground and dusk with the pair of the theme below', () => {
	const { tokens } = generate(() => {});
	const rose = tokens.match(/^        "rose": \{ (.*) \},?$/m)[1];
	for (const [set, below] of [['light', 'light'], ['black', 'dark'], ['duskLightContrast', 'lightContrast'], ['duskBlackContrast', 'darkContrast']]) {
		assert.match(rose, new RegExp(`(^|, )${set}: \\{ accent: "${ROSE[below]}", textOnAccent: "#[0-9a-f]{6}" \\}`), set);
	}
	assert.match(tokens, /^        "himmel": \{ light: \{ accent: "#7b8892", textOnAccent: "#1f1a14" \}, dark: /m);
});

test('an accent of sky that falls below 3:1 on the ground of any theme it shows in stops the generator', () => {
	assertRefused((t) => (t.themes['dusk-black'].bg = '#a08a88'), /the accent rose of sky in dusk-black: [\d.]+:1 on bg, needs 3:1.*colour\.md, "A picture's accents"/);
	assertRefused((t) => (t.themes['light-contrast'].surface = '#8a6a68'), /the accent rose of sky in light-contrast: [\d.]+:1 on surface, needs 3:1/);
});

test('the text on an accent of sky holds 4.5:1, and 7:1 under more contrast', async () => {
	const { expectAccentRules } = await import(pathToFileURL(generator).href);
	const color = await import(pathToFileURL(join(dist, 'rekta.color.js')).href);
	const lightPair = { accent: ROSE.light, 'on-accent': '#faf8f4' };
	const atLight = { probe: { light: lightPair, dark: lightPair, 'light-contrast': lightPair, 'dark-contrast': lightPair } };
	const light = { light: originalTokens.themes.light };
	assert.doesNotThrow(() => expectAccentRules(atLight, light, color));
	const contrast = { 'dusk-light-contrast': originalTokens.themes['dusk-light-contrast'] };
	assert.throws(() => expectAccentRules(atLight, contrast, color), /the accent probe of sky in dusk-light-contrast: on-accent on it is 6\.91:1, needs 7:1$/);
});

test('themes without the accent or the text on it stop the generator', () => {
	const withoutEither = (name) => (t) => {
		for (const theme of Object.values(t.themes)) delete theme[name];
	};
	assertRefused(withoutEither('accent'), /the product's accent: no colour accent in the themes/);
	assertRefused(withoutEither('on-accent'), /the product's accent: no colour on-accent in the themes/);
});

test('the sound recipe reaches the module as Rekta gives it', () => {
	const { tokens } = generate((t) => {
		t.sound.base = 441;
		t.sound.figures.refusal.notes = [[0, 0.5], [90, 0.25]];
		t.sound.silence.volume.locked = 0.3;
	});
	const recipe = JSON.parse(tokens.match(/^    readonly property var sound: \((.*)\)$/m)[1]);
	const expected = structuredClone(originalTokens.sound);
	expected.base = 441;
	expected.figures.refusal.notes = [[0, 0.5], [90, 0.25]];
	expected.silence.volume.locked = 0.3;
	assert.deepEqual(recipe, expected);
});

test('a part of the sound recipe without a mapping stops the generator', () => {
	assertRefused((t) => (t.sound.reverb = 0.2), /sound: expected .*, got .*reverb/);
	assertRefused((t) => (t.sound.figures.volume.level = 0.5), /sound\.figures\.volume: expected reason, notes, got level, notes, reason/);
	assertRefused((t) => (t.sound.silence.volume.asleep = 0), /sound\.silence\.volume: expected .*, got asleep, /);
	assertRefused((t) => delete t.sound.silence.critical.call, /sound\.silence\.critical: expected /);
});

test('a malformed value in the sound recipe stops the generator', () => {
	assertRefused((t) => (t.sound.decay = '400ms'), /sound\.decay: expected a number, got "400ms"/);
	assertRefused((t) => (t.sound.partials[1] = [2]), /sound\.partials: expected pairs of numbers/);
	assertRefused((t) => (t.sound.figures.volume.notes[0][1] = '1'), /sound\.figures\.volume: expected pairs of numbers/);
	assertRefused((t) => (t.sound.silence.volume.calm = '1'), /sound\.silence\.volume\.calm: expected a number, got "1"/);
});
