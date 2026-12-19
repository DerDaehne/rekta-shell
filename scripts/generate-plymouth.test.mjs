// Tests of scripts/generate-plymouth.mjs and of the theme scripts it writes, run with stand-ins for Plymouth's script library
// (plymouth-script-mock.mjs). The themes in Plymouth itself are shown by plymouth-boot.test.mjs.
//   REKTA_DESIGN_DIST=<dist> FIGTREE_LIGHT=<figtree-300.ttf> PLYMOUTH_TEMPLATE=<rekta.script.in> node --test scripts/generate-plymouth.test.mjs
import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { generate } from './generate-plymouth.mjs';
import { expectedLayout, expectedSegment, readTokens, roundHalfUp } from './plymouth-expect.mjs';
import { pngSize, runTheme } from './plymouth-script-mock.mjs';

const dist = process.env.REKTA_DESIGN_DIST;
const font = process.env.FIGTREE_LIGHT;
const template = process.env.PLYMOUTH_TEMPLATE;
assert.ok(dist && font && template, 'REKTA_DESIGN_DIST, FIGTREE_LIGHT and PLYMOUTH_TEMPLATE must be set');
const tokens = readTokens(dist);

let work;
before(() => {
	work = mkdtempSync(join(tmpdir(), 'generate-plymouth-'));
	generate(dist, font, template, join(work, 'themes'));
});
after(() => rmSync(work, { recursive: true, force: true }));

const themeDir = (name) => join(work, 'themes', name);
const LOGO = { file: '/test/bgrt.bmp', width: 160, height: 160 };
const logoFile = '/test/bgrt.bmp';
const run = (name, options) => runTheme({ directory: themeDir(name), logoFile, ...options });
const word = () => pngSize(join(themeDir('rekta'), 'word.png'));

// The generator, run on changed copies of the tokens; returns the error it stops with, or null.
function refusal(change, files = {}) {
	const copy = mkdtempSync(join(tmpdir(), 'generate-plymouth-tokens-'));
	try {
		const changed = structuredClone(tokens);
		change(changed);
		writeFileSync(join(copy, 'rekta.tokens.json'), JSON.stringify(changed));
		const templatePath = files.template ?? template;
		try {
			generate(copy, files.font ?? font, templatePath, join(copy, 'out'));
			return null;
		} catch (error) {
			return error.message;
		}
	} finally {
		rmSync(copy, { recursive: true, force: true });
	}
}

const NEEDED = [
	['spacing', 'space-s'], ['spacing', 'space-m'], ['spacing', 'space-xl'],
	['breakpoint', 'bp-sideways-scroll-min'], ['breakpoint', 'bp-short-height'],
	['motion', 'busy-large-track'], ['motion', 'busy-segment'], ['motion', 'busy-from'], ['motion', 'busy-to'], ['motion', 'duration-busy'],
	['typography', 'font-size-nav'], ['typography', 'line-height-nav'], ['typography', 'font-weight-light'], ['typography', 'font-ascent'], ['typography', 'font-descent'],
];

for (const [group, name] of NEEDED) {
	test(`the generator stops when ${group}.${name} is missing`, () => {
		assert.match(refusal((t) => delete t[group][name]), new RegExp(name.replace(/[-.]/g, '\\$&')));
	});
}

for (const [theme, colour] of [['light', 'bg'], ['light', 'text-primary'], ['dark', 'bg'], ['dark', 'text-primary'], ['black', 'bg'], ['black', 'text-primary']]) {
	test(`the generator stops when the ${theme} theme has no ${colour}`, () => {
		assert.match(refusal((t) => delete t.themes[theme][colour]), new RegExp(`themes.${theme}.${colour}`));
	});
}

test('the generator does not read the deprecated beads tokens', () => {
	const stripped = refusal((t) => {
		for (const group of Object.values(t)) if (group && typeof group === 'object') for (const key of Object.keys(group)) if (/beads/.test(key)) delete group[key];
	});
	assert.equal(stripped, null);
});

test('a template placeholder that nothing sets stops the generator', () => {
	const copy = mkdtempSync(join(tmpdir(), 'generate-plymouth-template-'));
	try {
		writeFileSync(join(copy, 'rekta.script.in'), `${readFileSync(template, 'utf8')}\nx = @NOT_A_TOKEN@;\n`);
		assert.match(refusal(() => {}, { template: join(copy, 'rekta.script.in') }), /NOT_A_TOKEN/);
	} finally {
		rmSync(copy, { recursive: true, force: true });
	}
});

test('a font that is not Figtree at the light weight stops the generator', () => {
	const copy = mkdtempSync(join(tmpdir(), 'generate-plymouth-font-'));
	try {
		copyFileSync(font, join(copy, 'figtree-400.ttf'));
		assert.match(refusal(() => {}, { font: join(copy, 'figtree-400.ttf') }), /light weight 300/);
	} finally {
		rmSync(copy, { recursive: true, force: true });
	}
});

test('the unchanged tokens generate both themes with their descriptor, script and pictures', () => {
	for (const name of ['rekta', 'rekta-light']) {
		const descriptor = readFileSync(join(themeDir(name), `${name}.plymouth`), 'utf8');
		assert.match(descriptor, /^ModuleName=script$/m);
		assert.match(descriptor, new RegExp(`^ScriptFile=.*/${name}/${name}\\.script$`, 'm'));
		for (const picture of ['word.png', 'word-logo.png', 'line.png', 'line-logo.png']) assert.ok(pngSize(join(themeDir(name), picture)).width > 0, picture);
	}
});

test('the word is Rekta\'s line box at nav\'s top size: line-height-nav times it high', () => {
	const nav = tokens.typography['font-size-nav'];
	assert.equal(word().height, Math.round(tokens.typography['line-height-nav'] * nav.max));
});

test('the path to the firmware logo stands once, in the descriptor, and the script names no file of the kernel', () => {
	for (const name of ['rekta', 'rekta-light']) {
		const descriptor = readFileSync(join(themeDir(name), `${name}.plymouth`), 'utf8');
		const script = readFileSync(join(themeDir(name), `${name}.script`), 'utf8');
		assert.equal(descriptor.match(/bgrt\/image/g).length, 1);
		assert.equal(descriptor.match(/^logo_file=/gm).length, 1);
		assert.doesNotMatch(script, /bgrt|\/sys\//);
	}
});

test('the script holds no colour, size, duration or track of its own: every number it starts from is generated', () => {
	const template = readFileSync(process.env.PLYMOUTH_TEMPLATE, 'utf8');
	const numbers = template.replace(/^\s*#.*$/gm, '').match(/\b\d+(\.\d+)?\b/g) ?? [];
	// 0, 1 and 2 count and order sprites; 0.5 rounds; 1000 turns frames into ms; the rest would be a measure.
	assert.deepEqual([...new Set(numbers)].filter((n) => !['0', '1', '2', '3', '0.5', '1000'].includes(n)), []);
});

const SIZES = [[1920, 1080], [3840, 2160], [1366, 768], [800, 600], [759, 800], [1920, 480], [1920, 481], [1080, 1920]];

for (const [width, height] of SIZES) {
	for (const withLogo of [false, true]) {
		test(`on ${width}x${height} ${withLogo ? 'with' : 'without'} a logo the word, line and logo stand where Rekta's rule puts them`, () => {
			const state = run('rekta', { displays: [{ width, height }], logo: withLogo ? LOGO : null });
			state.frames(19);
			const expected = expectedLayout(tokens, { width, height, logo: withLogo ? LOGO : null, word: word() });
			const [wordSprite, lineSprite, logoSprite] = [2, 3, 1].map((z) => state.sprites.find((s) => s.z === z));
			assert.equal(wordSprite.y, roundHalfUp(expected.wordTop));
			assert.equal(wordSprite.y + wordSprite.image.height, roundHalfUp(expected.wordTop) + expected.wordHeight);
			assert.equal(wordSprite.x, roundHalfUp((width - expected.wordWidth) / 2));
			assert.equal(lineSprite.y, roundHalfUp(expected.lineTop));
			assert.equal(lineSprite.image.height, tokens.spacing['space-s']);
			assert.equal(logoSprite?.y, withLogo ? roundHalfUp(expected.logoTop) : undefined);
			assert.equal(logoSprite?.x, withLogo ? roundHalfUp(expected.logoX) : undefined);
		});
	}
}

test('on 1920x1080 without a logo the line stands 4 px above the middle between 38.2 % of the height and the word', () => {
	const state = run('rekta', { displays: [{ width: 1920, height: 1080 }] });
	state.frames(1);
	assert.equal(state.sprites.find((s) => s.z === 3).y, 671);
	assert.equal(state.sprites.find((s) => s.z === 2).y, 938);
});

test('with a logo the free area ends at its lower edge, with its middle at 38.2 % of the height', () => {
	const state = run('rekta', { displays: [{ width: 1920, height: 1080 }], logo: LOGO });
	state.frames(1);
	const logo = state.sprites.find((s) => s.z === 1);
	assert.equal(logo.y, 332);
	assert.equal(logo.x, 880);
	assert.equal(state.sprites.find((s) => s.z === 3).y, roundHalfUp((412 + 80 + 938.4) / 2 - 4));
});

test('the segment starts left of the track, crosses it from the left to the right and leaves right of it, as BusySegment does', () => {
	const state = run('rekta', { displays: [{ width: 1920, height: 1080 }] });
	const rate = tokens.motion['duration-busy'] / 1000 * state.refreshRate;
	assert.equal(state.refreshRate, 60);
	assert.equal(rate, 72);
	const seen = [];
	for (let ms = 0; ms < tokens.motion['duration-busy']; ms += 1000 / state.refreshRate) {
		state.frames(1);
		const line = state.sprites.find((s) => s.z === 3);
		seen.push({ ms, opacity: line.opacity, x: line.x, width: line.image?.width });
	}
	const visible = seen.filter((s) => s.opacity === 1);
	assert.ok(visible.length > 0 && visible.length < seen.length);
	assert.deepEqual(visible.map((s) => s.x), [...visible.map((s) => s.x)].sort((a, b) => a - b));
	const track = expectedLayout(tokens, { width: 1920, height: 1080, logo: null, word: word() });
	for (const s of visible) assert.ok(s.x >= roundHalfUp(track.trackX) && s.x + s.width <= roundHalfUp(track.trackX) + roundHalfUp(track.trackWidth));
});

for (const ms of [0, 300, 900]) {
	test(`the segment at ${ms} ms is where BusySegment puts it: left edge ${ms === 0 ? '-0.35' : ms === 300 ? '0' : '0.7'} of the track, 0.3 of it wide`, () => {
		const state = run('rekta', { displays: [{ width: 1920, height: 1080 }] });
		const expected = expectedSegment(tokens, ms);
		const drawn = state.context.segment_at(ms);
		assert.ok(Math.abs(drawn.left - expected.left) < 1e-12);
		assert.ok(Math.abs(drawn.right - expected.right) < 1e-12);
		state.frames(ms / (1000 / 60) + 1);
		const line = state.sprites.find((s) => s.z === 3);
		const track = 0.8 * 1920;
		const left = roundHalfUp(Math.max(0, expected.left * track));
		const right = roundHalfUp(Math.min(track, expected.right * track));
		assert.equal(line.opacity, right > left ? 1 : 0);
		if (right > left) assert.deepEqual([line.x, line.image.width], [roundHalfUp(0.1 * 1920) + left, right - left]);
	});
}

test('after a whole cycle the segment starts again at the left', () => {
	const state = run('rekta', { displays: [{ width: 1920, height: 1080 }] });
	state.frames(1);
	const first = state.sprites.find((s) => s.z === 3).opacity;
	state.frames(72);
	assert.equal(state.sprites.find((s) => s.z === 3).opacity, first);
	assert.equal(state.context.frame, 1);
});

test('every screen shows its own word, line and logo within its own place, side by side', () => {
	const screens = [{ width: 1920, height: 1080 }, { width: 1080, height: 1920 }, { width: 800, height: 600 }];
	const state = run('rekta', { displays: screens, logo: LOGO });
	state.frames(19);
	let origin = 0;
	screens.forEach((screen, i) => {
		assert.deepEqual([state.screens[i].x, state.screens[i].y], [origin, 0]);
		const expected = expectedLayout(tokens, { ...screen, logo: LOGO, word: word() });
		const here = state.sprites.filter((s) => s.x >= origin && s.x < origin + screen.width);
		assert.equal(here.length, 3);
		for (const sprite of here) assert.ok(sprite.x + (sprite.image?.width ?? 0) <= origin + screen.width);
		assert.equal(here.find((s) => s.z === 2).y, roundHalfUp(expected.wordTop));
		assert.equal(here.find((s) => s.z === 1).x, origin + roundHalfUp(expected.logoX));
		origin += screen.width;
	});
});

test('a screen that appears or changes size after the start gets its own set at the next frame', () => {
	const state = run('rekta', { displays: [{ width: 1920, height: 1080 }] });
	const lastWordFrom = (origin) => state.sprites.filter((s) => s.z === 2 && s.x >= origin).at(-1);
	state.frames(1);
	state.screens.push({ width: 1366, height: 768, x: 0, y: 0 });
	state.screens[0].x = 100;
	state.frames(1);
	assert.deepEqual(state.screens.map((s) => s.x), [0, 1920]);
	let expected = expectedLayout(tokens, { width: 1366, height: 768, logo: null, word: word() });
	assert.deepEqual([lastWordFrom(1920).x, lastWordFrom(1920).y], [1920 + roundHalfUp((1366 - expected.wordWidth) / 2), roundHalfUp(expected.wordTop)]);
	state.screens[1].width = 1280;
	state.frames(1);
	expected = expectedLayout(tokens, { width: 1280, height: 768, logo: null, word: word() });
	assert.equal(lastWordFrom(1920).x, 1920 + roundHalfUp((1280 - expected.wordWidth) / 2));
});

test('the ground follows the logo: black and the dark theme\'s ink with one, the theme\'s own without', () => {
	const channels = (hex) => [1, 3, 5].map((i) => (parseInt(hex.slice(i, i + 2), 16) + 0.5) / 255);
	const ground = (name, logo) => run(name, { displays: [{ width: 1920, height: 1080 }], logo }).background.find(([where]) => where === 'top').slice(1);
	for (const [name, theme] of [['rekta', 'dark'], ['rekta-light', 'light']]) {
		assert.deepEqual(ground(name, null), channels(tokens.themes[theme].bg));
		assert.deepEqual(ground(name, LOGO), channels(tokens.themes.black.bg));
	}
	assert.notDeepEqual(ground('rekta-light', null), ground('rekta-light', LOGO));
});

test('with a logo the word and the line are in the black ground\'s ink in both themes, without one in the theme\'s own', () => {
	const files = (name, logo) => {
		const state = run(name, { displays: [{ width: 1920, height: 1080 }], logo });
		state.frames(19);
		return state.sprites.filter((s) => s.image).map((s) => s.image.file).filter((f) => /^(word|line)/.test(f)).sort();
	};
	for (const name of ['rekta', 'rekta-light']) {
		assert.deepEqual(files(name, null), ['line.png', 'word.png']);
		assert.deepEqual(files(name, LOGO), ['line-logo.png', 'word-logo.png']);
	}
});

test('a missing logo file leaves the screen to the word and the line and no logo sprite', () => {
	const state = run('rekta', { displays: [{ width: 1920, height: 1080 }] });
	state.frames(1);
	assert.equal(state.sprites.find((s) => s.z === 1), undefined);
});

// A firmware's logo is rarely square; Plymouth's two-step places it in whole pixels, cutting (plugin.c:523–524).
for (const [width, height, logo] of [[1920, 1080, { width: 240, height: 96 }], [1366, 768, { width: 241, height: 97 }], [1080, 1920, { width: 300, height: 120 }]]) {
	test(`on ${width}x${height} a ${logo.width}x${logo.height} logo stands where two-step puts it and the free area ends at its lower edge`, () => {
		const state = run('rekta', { displays: [{ width, height }], logo: { file: logoFile, ...logo } });
		state.frames(1);
		const x = Math.trunc((width - logo.width) / 2);
		const y = Math.trunc(height * 382 / 1000) - Math.trunc(logo.height / 2);
		const sprite = state.sprites.find((s) => s.z === 1);
		assert.deepEqual([sprite.x, sprite.y], [x, y]);
		const wordTop = expectedLayout(tokens, { width, height, logo: null, word: word() }).wordTop;
		assert.equal(state.sprites.find((s) => s.z === 3).y, roundHalfUp((y + logo.height + wordTop) / 2 - tokens.spacing['space-s'] / 2));
	});
}

test('the line\'s picture is scaled again only when its width changes: once, while the segment is whole inside the track', () => {
	const state = run('rekta', { displays: [{ width: 1920, height: 1080 }] });
	const trackEnd = 0.1 * 1920 + 0.8 * 1920;
	let [visible, changed, last] = [0, 0, null];
	for (let frame = 0; frame < 72; frame++) {
		state.frames(1);
		const line = state.sprites.find((s) => s.z === 3);
		if (line.opacity !== 1) continue;
		visible++;
		if (line.image !== last) changed++;
		last = line.image;
		assert.ok(line.x + line.image.width <= trackEnd);
	}
	assert.ok(visible > 60);
	assert.ok(changed <= visible - 30, `${changed} of ${visible} frames scaled the picture again`);
});

test('on every width the line stays inside the track in every frame, 2048 px included', () => {
	const widths = [...range(1000, 1100), ...range(2000, 2100), 1366, 1920, 2560, 3440, 3840, 5120, 7680];
	assert.deepEqual(widths.flatMap(overshootsOf), []);
});

function overshootsOf(width) {
	const state = run('rekta', { displays: [{ width, height: 1080 }] });
	const track = expectedLayout(tokens, { width, height: 1080, logo: null, word: word() });
	const trackEnd = roundHalfUp(track.trackX) + roundHalfUp(track.trackWidth);
	const overshoots = [];
	for (let frame = 0; frame < 72; frame++) {
		state.frames(1);
		const line = state.sprites.find((s) => s.z === 3);
		if (line.opacity === 1 && line.x + line.image.width > trackEnd) overshoots.push(`${width} px: ${line.x + line.image.width} past ${trackEnd}`);
	}
	return overshoots;
}

function range(from, to) {
	return Array.from({ length: to - from + 1 }, (_, i) => from + i);
}
