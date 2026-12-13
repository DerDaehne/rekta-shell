// The Plymouth themes shown by Plymouth itself (its X11 renderer on a virtual screen, nix/plymouth-shot.nix), measured in
// what it draws. The numbers come from Rekta's rule for the start of a device (plymouth-expect.mjs).
//   REKTA_DESIGN_DIST=<dist> PLYMOUTH_THEMES=<dir with rekta and rekta-light> node --test scripts/plymouth-boot.test.mjs
// with rekta-plymouth-shot and magick on the PATH.
import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expectedLayout, readTokens, roundHalfUp } from './plymouth-expect.mjs';
import { pngSize } from './plymouth-script-mock.mjs';

const dist = process.env.REKTA_DESIGN_DIST;
const themes = process.env.PLYMOUTH_THEMES;
assert.ok(dist && themes, 'REKTA_DESIGN_DIST and PLYMOUTH_THEMES must be set');
const tokens = readTokens(dist);
const wordPicture = pngSize(join(themes, 'rekta', 'word.png'));

let work;
before(() => {
	work = mkdtempSync(join(tmpdir(), 'plymouth-boot-'));
	// A logo like a firmware's: its own black ground, a light square inset by 20 px on each side.
	execFileSync('magick', ['-size', '160x160', 'xc:black', '-fill', '#d0d0d0', '-draw', 'rectangle 20,20 139,139', '-depth', '8', `BMP3:${join(work, 'logo.bmp')}`]);
});
after(() => rmSync(work, { recursive: true, force: true }));

const LOGO = { width: 160, height: 160 };
const hex = (colour) => [1, 3, 5].map((i) => parseInt(colour.slice(i, i + 2), 16));

function shoot(theme, size, extra = [], shots = 1) {
	const out = join(work, `${theme}-${size}-${Math.random().toString(36).slice(2)}.png`);
	execFileSync('rekta-plymouth-shot', [join(themes, theme), size, out, ...extra, ...(shots > 1 ? ['--shots', String(shots)] : [])], { stdio: ['ignore', 'inherit', 'inherit'] });
	return shots > 1 ? Array.from({ length: shots }, (_, i) => out.replace(/\.png$/, `-${i + 1}.png`)) : [out];
}

function read(file) {
	const [width, height] = execFileSync('magick', ['identify', '-format', '%w %h', file], { encoding: 'utf8' }).split(' ').map(Number);
	const data = execFileSync('magick', [file, '-depth', '8', 'rgb:-'], { maxBuffer: 1 << 28 });
	return { width, height, at: (x, y) => [0, 1, 2].map((c) => data[(y * width + x) * 3 + c]) };
}

// The box round the pixels of a region that are not the ground (by more than a little: edges are smoothed).
function inkBox(picture, ground, [left, top, right, bottom], tolerance = 40) {
	const box = { left: Infinity, top: Infinity, right: -1, bottom: -1 };
	for (let y = top; y < bottom; y++) {
		for (let x = left; x < right; x++) {
			if (picture.at(x, y).every((v, c) => Math.abs(v - ground[c]) <= tolerance)) continue;
			Object.assign(box, { left: Math.min(box.left, x), top: Math.min(box.top, y), right: Math.max(box.right, x + 1), bottom: Math.max(box.bottom, y + 1) });
		}
	}
	return box.right < 0 ? null : box;
}

const near = (actual, expected, by, message) => assert.ok(Math.abs(actual - expected) <= by, `${message}: ${actual} is not within ${by} of ${expected}`);

// The word at the bottom, centred, its ink where Rekta's line box puts it.
function expectWord(picture, ground, width, height, logo) {
	const expected = expectedLayout(tokens, { width, height, logo, word: wordPicture });
	const scale = expected.wordHeight / wordPicture.height;
	const box = inkBox(picture, ground, [0, Math.floor(expected.wordTop) - 2, width, height]);
	assert.ok(box, 'the word is drawn');
	near((box.left + box.right) / 2, width / 2, 2, 'the word is centred');
	near(box.bottom, roundHalfUp(expected.wordTop) + 73 * scale, 2.5, 'the word stands on its baseline in the line box');
	near(box.bottom - box.top, 52 * scale, 3, 'the word has its size');
}

// The line in some picture of a burst: where it is drawn, it is 8 px thick on the row Rekta gives it, inside the track.
function expectLine(pictures, ground, width, height, logo) {
	const expected = expectedLayout(tokens, { width, height, logo, word: wordPicture });
	const [markBottom, wordTop] = [Math.ceil(expected.markBottom), Math.floor(expected.wordTop)];
	const boxes = pictures.map((p) => inkBox(p, ground, [0, markBottom + 1, width, wordTop - 1])).filter(Boolean);
	assert.ok(boxes.length >= 3, `the line is drawn in most pictures of a burst (${boxes.length})`);
	for (const box of boxes) {
		assert.equal(box.top, roundHalfUp(expected.lineTop));
		assert.equal(box.bottom - box.top, tokens.spacing['space-s']);
		assert.ok(box.left >= roundHalfUp(expected.trackX) && box.right <= roundHalfUp(expected.trackX) + roundHalfUp(expected.trackWidth));
	}
	assert.ok(new Set(boxes.map((b) => b.left)).size > 1 || new Set(boxes.map((b) => b.right)).size > 1, 'the line moves');
}

for (const [theme, colours] of [['rekta', 'dark'], ['rekta-light', 'light']]) {
	test(`${theme} without a logo: the ${colours} ground, the word at the bottom and the line from left to right (1920x1080)`, () => {
		const ground = hex(tokens.themes[colours].bg);
		const pictures = shoot(theme, '1920x1080', [], 8).map(read);
		assert.deepEqual(pictures[0].at(3, 3), ground);
		assert.deepEqual(pictures[0].at(1916, 1076), ground);
		expectWord(pictures[0], ground, 1920, 1080, null);
		expectLine(pictures, ground, 1920, 1080, null);
		assert.equal(inkBox(pictures[0], ground, [0, 0, 1920, 330]), null, 'only the ground above the free area');
	});
}

for (const theme of ['rekta', 'rekta-light']) {
	test(`${theme} with a logo: black ground, the logo in the middle at 38.2 % of the height, the word and the line between and below (1920x1080)`, () => {
		const ground = hex(tokens.themes.black.bg);
		const pictures = shoot(theme, '1920x1080', ['--logo', join(work, 'logo.bmp')], 8).map(read);
		assert.deepEqual(pictures[0].at(3, 3), ground);
		const expected = expectedLayout(tokens, { width: 1920, height: 1080, logo: LOGO, word: wordPicture });
		const mark = inkBox(pictures[0], ground, [0, 0, 1920, Math.floor(expected.markBottom) + 3]);
		assert.deepEqual(mark, { left: roundHalfUp(expected.logoX) + 20, top: roundHalfUp(expected.logoTop) + 20, right: roundHalfUp(expected.logoX) + 140, bottom: roundHalfUp(expected.logoTop) + 140 });
		assert.deepEqual(pictures[0].at(roundHalfUp(expected.logoX) + 80, roundHalfUp(expected.logoTop) + 80), [0xd0, 0xd0, 0xd0]);
		expectWord(pictures[0], ground, 1920, 1080, LOGO);
		expectLine(pictures, ground, 1920, 1080, LOGO);
		const ink = hex(tokens.themes.black['text-primary']);
		const region = [0, Math.ceil(expected.markBottom) + 1, 1920, 900];
		const drawn = pictures.find((p) => inkBox(p, ground, region));
		const line = inkBox(drawn, ground, region);
		assert.deepEqual(drawn.at(line.left + 20, line.top + 4), ink, 'the line is in the black ground\'s ink');
	});
}

test('a logo that is not square and has odd sizes stands where two-step puts it, in whole pixels cut off, and the line runs below its lower edge (1366x768)', () => {
	const logo = { width: 241, height: 97 };
	execFileSync('magick', ['-size', '241x97', 'xc:black', '-fill', '#d0d0d0', '-draw', 'rectangle 20,20 220,76', '-depth', '8', `BMP3:${join(work, 'wide.bmp')}`]);
	const ground = hex(tokens.themes.black.bg);
	const pictures = shoot('rekta', '1366x768', ['--logo', join(work, 'wide.bmp')], 8).map(read);
	const expected = expectedLayout(tokens, { width: 1366, height: 768, logo, word: wordPicture });
	assert.deepEqual([expected.logoX, expected.logoTop], [562, 245]);
	const mark = inkBox(pictures[0], ground, [0, 0, 1366, expected.markBottom + 3]);
	assert.deepEqual(mark, { left: expected.logoX + 20, top: expected.logoTop + 20, right: expected.logoX + 221, bottom: expected.logoTop + 77 });
	expectLine(pictures, ground, 1366, 768, logo);
});

test('a file that is no picture, one that is not 24 bit and an empty one are no logo: the theme\'s own ground and nothing above the free area', () => {
	const ground = hex(tokens.themes.dark.bg);
	writeFileSync(join(work, 'garbage.bmp'), 'this is not a picture, only text\n'.repeat(8));
	execFileSync('magick', ['-size', '160x160', 'xc:black', '-fill', 'white', '-draw', 'rectangle 20,20 139,139', '-colors', '2', '-type', 'palette', `BMP3:${join(work, 'paletted.bmp')}`]);
	writeFileSync(join(work, 'empty.bmp'), '');
	for (const file of ['garbage.bmp', 'paletted.bmp', 'empty.bmp']) {
		const [path] = shoot('rekta', '1366x768', ['--logo', join(work, file)]);
		const picture = read(path);
		assert.deepEqual(picture.at(3, 3), ground, file);
		assert.equal(inkBox(picture, ground, [0, 0, 1366, 280]), null, file);
	}
});

test('3840x2160, 1366x768 and 800x600 show the word centred at the bottom on the theme\'s ground', () => {
	for (const [width, height] of [[3840, 2160], [1366, 768], [800, 600]]) {
		const ground = hex(tokens.themes.dark.bg);
		const [path] = shoot('rekta', `${width}x${height}`);
		const picture = read(path);
		assert.deepEqual(picture.at(3, 3), ground);
		expectWord(picture, ground, width, height, null);
	}
});

test('two screens each show the ground, the word and the line within their own area', () => {
	const ground = hex(tokens.themes.dark.bg);
	const pictures = shoot('rekta', '1440x600', ['--heads'], 8).map(read);
	for (const [left, width, height] of [[0, 800, 600], [800, 640, 480]]) {
		const part = (picture) => ({ width, height, at: (x, y) => picture.at(left + x, y) });
		assert.deepEqual(part(pictures[0]).at(3, 3), ground);
		expectWord(part(pictures[0]), ground, width, height, null);
		expectLine(pictures.map(part), ground, width, height, null);
	}
});

test('at a scale of 2 the theme still starts and draws the word', () => {
	const ground = hex(tokens.themes.dark.bg);
	const [path] = shoot('rekta', '1920x1080', ['--scale', '2']);
	const picture = read(path);
	assert.deepEqual(picture.at(3, 3), ground);
	assert.ok(inkBox(picture, ground, [0, 700, 1920, 1080]));
});
