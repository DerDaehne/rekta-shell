// Tests of scripts/generate-sounds.mjs: they listen to the files it writes, never to the numbers it computes.
//   REKTA_DESIGN_DIST=<dist> FREEDESKTOP_SOUNDS=<share/sounds/freedesktop> node --test scripts/generate-sounds.test.mjs
import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { generate } from './generate-sounds.mjs';

const dist = process.env.REKTA_DESIGN_DIST;
const freedesktop = process.env.FREEDESKTOP_SOUNDS;
assert.ok(dist && freedesktop, 'REKTA_DESIGN_DIST and FREEDESKTOP_SOUNDS must be set');
const tokens = JSON.parse(readFileSync(join(dist, 'rekta.tokens.json'), 'utf8'));

let work;
before(() => {
	work = mkdtempSync(join(tmpdir(), 'generate-sounds-'));
	generate(dist, join(work, 'rekta'));
});
after(() => rmSync(work, { recursive: true, force: true }));

const RATE = 48000;
const sound = (name) => join(work, 'rekta/stereo', name);

function heard(name) {
	const file = readFileSync(sound(`${name}.wav`));
	assert.equal(file.toString('latin1', 0, 4), 'RIFF');
	assert.equal(file.readUInt32LE(4), file.length - 8);
	assert.deepEqual([file.readUInt16LE(20), file.readUInt16LE(22), file.readUInt32LE(24), file.readUInt16LE(34)], [1, 1, RATE, 16]);
	assert.equal(file.readUInt32LE(40), file.length - 44);
	return Array.from({ length: (file.length - 44) / 2 }, (_, i) => file.readInt16LE(44 + i * 2) / 32768);
}

// Names the first byte that differs: assert.deepEqual on whole files fills the memory before it says anything.
function same(name, other) {
	const [file, model] = [name, other].map((each) => readFileSync(sound(`${each}.wav`)));
	assert.equal(file.length, model.length, `${name} is as long as ${other}`);
	assert.equal(file.findIndex((byte, i) => byte !== model[i]), -1, `${name} differs from ${other} at this byte`);
}

const lengthOf = (values) => Math.round((values.length * 1000) / RATE);
const peakOf = (values) => values.reduce((peak, value) => Math.max(peak, Math.abs(value)), 0);
const at = (values, from, to) => values.slice((from * RATE) / 1000, (to * RATE) / 1000);

// How strongly a frequency sounds in a stretch.
function strength(values, frequency) {
	const turn = (2 * Math.PI * frequency) / RATE;
	const cosine = values.reduce((sum, value, i) => sum + value * Math.cos(turn * i), 0);
	const sine = values.reduce((sum, value, i) => sum + value * Math.sin(turn * i), 0);
	return (2 * Math.hypot(cosine, sine)) / values.length;
}

function pitch(values) {
	const candidates = Array.from({ length: 120 }, (_, i) => 300 + i * 10);
	return candidates.reduce((best, frequency) => (strength(values, frequency) > strength(values, best) ? frequency : best));
}

// The figures as docs/sound.md writes them: the milliseconds its last tone ends at, and the pitch of each tone in Hz.
const FIGURES = [
	['message', 550, [[0, 590], [150, 880]]],
	['message-attention', 1000, [[0, 590], [150, 880], [450, 590], [600, 880]]],
	['dialog-error', 500, [[0, 440], [100, 440]]],
	['audio-volume-change', 400, [[0, 590]]],
];

for (const [name, length, tones] of FIGURES) {
	test(`${name} sounds for ${length} ms, each tone at its own pitch and time`, () => {
		const values = heard(name);
		assert.equal(lengthOf(values), length);
		for (const [start, frequency] of tones) {
			assert.ok(Math.abs(pitch(at(values, start + 6, start + 90)) - frequency) <= 10, `the tone at ${start} ms`);
			const [before, attacked] = [at(values, start - 5, start), at(values, start, start + 15)].map(peakOf);
			assert.ok(attacked > 1.5 * before && attacked > 0.05, `the tone at ${start} ms begins there`);
		}
	});
}

// Rekta's recipe computed a second time, from the words of docs/sound.md ("The tone"), at 0.3 of its level.
test('every sample of every file is the recipe, and the family keeps its level', () => {
	const figures = {
		message: [[[0, 1], [150, 1.5]], 1], 'message-new-instant-quiet': [[[0, 1], [150, 1.5]], 0.4],
		'message-attention': [[[0, 1], [150, 1.5], [450, 1], [600, 1.5]], 1], 'message-attention-quiet': [[[0, 1], [150, 1.5], [450, 1], [600, 1.5]], 0.4],
		'dialog-error': [[[0, 0.75], [100, 0.75]], 1], 'dialog-error-quiet': [[[0, 0.75], [100, 0.75]], 0.4],
		'audio-volume-change': [[[0, 1]], 1],
	};
	const envelope = (t) => (t <= 6 ? 0.0001 * Math.exp((Math.log(5000) * t) / 6) : 0.5 * Math.exp((-Math.log(5000) * (t - 6)) / 394));
	const wave = (t, hz) => [[1, 0.75], [2, 0.18], [3, 0.05]].reduce((sum, [n, share]) => sum + share * Math.sin((2 * Math.PI * hz * n * t) / 1000), 0);
	for (const [name, [notes, factor]] of Object.entries(figures)) {
		const off = heard(name).findIndex((value, i) => {
			const t = i / 48;
			const due = notes.filter(([start]) => t >= start && t <= start + 400).reduce((sum, [start, note]) => sum + envelope(t - start) * wave(t - start, 587 * note), 0);
			return Math.abs(value * 32768 - due * 0.3 * factor * 32767) > 0.51;
		});
		assert.equal(off, -1, `${name} leaves the recipe at sample ${off}`);
	}
	assert.match(readFileSync(join(work, 'rekta/index.theme'), 'utf8'), /^Directories=stereo$[^]*^\[stereo\]\nOutputProfile=stereo$/m);
});

test('no sound clips, and each starts and ends in silence', () => {
	for (const file of readdirSync(join(work, 'rekta/stereo')).filter((name) => name.endsWith('.wav'))) {
		const values = heard(file.slice(0, -4));
		assert.ok(peakOf(values) < 0.3, file);
		assert.ok(Math.abs(values[0]) < 0.001 && Math.abs(values.at(-1)) < 0.001, file);
	}
});

test('a quiet form is the same figure at the recipe factor, for each event that is ever quieter', () => {
	const pairs = { message: 'message-new-instant-quiet', 'message-attention': 'message-attention-quiet', 'dialog-error': 'dialog-error-quiet' };
	for (const [full, quiet] of Object.entries(pairs)) {
		const [loud, soft] = [heard(full), heard(quiet)];
		assert.equal(loud.length, soft.length);
		assert.ok(Math.abs(peakOf(soft) / peakOf(loud) - 0.4) < 0.002, quiet);
	}
});

// libcanberra's lookup in one theme: the exact name, then the name cut at each last dash; a .disabled file ends it.
function answer(name) {
	for (let part = name; ; part = part.slice(0, part.lastIndexOf('-'))) {
		if (existsSync(sound(`${part}.disabled`))) return 'silent';
		if (existsSync(sound(`${part}.wav`))) return part;
		if (!part.includes('-')) return 'the next theme';
	}
}

test('every sound of the fallback theme freedesktop is the family or silent, except the speaker test', () => {
	const names = readdirSync(join(freedesktop, 'stereo')).map((file) => file.replace(/\.\w+$/, ''));
	assert.ok(names.includes('dialog-warning') && names.includes('power-plug'));
	const strangers = names.filter((name) => answer(name) === 'the next theme');
	assert.deepEqual(strangers.filter((name) => !/^audio-(channel|test)-/.test(name)), []);
});

test('the names programs ask for find their figure', () => {
	const figures = {
		'message-new-instant': 'message', 'message-new-email': 'message', 'message-attention': 'message-attention',
		'dialog-error-serious': 'dialog-error', 'dialog-error-critical': 'dialog-error', 'bell-window-system': 'bell',
		'audio-volume-change': 'audio-volume-change', 'alarm-clock-elapsed': 'alarm', 'phone-incoming-call': 'phone',
		'dialog-warning': 'silent', 'trash-empty': 'silent', 'power-unplug': 'silent', 'message-sent-instant': 'silent',
	};
	for (const [name, figure] of Object.entries(figures)) assert.equal(answer(name), figure, name);
	same('bell', 'dialog-error');
	same('alarm', 'message');
	same('phone', 'message');
	for (const name of ['message', 'message-new-email', 'alarm-clock-elapsed', 'phone-incoming-call', 'bell', 'bell-window-system', 'dialog-error-serious', 'dialog-error-critical']) {
		const [loud, soft] = [heard(answer(name)), heard(answer(`${name}-quiet`))];
		assert.ok(Math.abs(peakOf(soft) / peakOf(loud) - 0.4) < 0.002, name);
	}
});

test('a recipe the generator cannot map stops it', () => {
	const refusal = (change) => {
		const copy = mkdtempSync(join(tmpdir(), 'generate-sounds-tokens-'));
		try {
			const changed = structuredClone(tokens);
			change(changed.sound);
			writeFileSync(join(copy, 'rekta.tokens.json'), JSON.stringify(changed));
			generate(copy, join(copy, 'out'));
			return null;
		} catch (error) {
			return error.message;
		} finally {
			rmSync(copy, { recursive: true, force: true });
		}
	};
	assert.equal(refusal(() => {}), null);
	assert.match(refusal((sound) => { sound.figures.farewell = sound.figures.volume; }), /no file for the figure\(s\) farewell/);
	assert.match(refusal((sound) => { sound.silence.refusal.music = 0.2; }), /refusal has 2 quieter factors/);
	assert.match(refusal((sound) => { sound.silence.volume.call = 0.4; }), /volume is quieter by 0.4, which has no file/);
	assert.match(refusal((sound) => { sound.silence.critical.call = 1; sound.silence.critical.music = 1; }), /critical is never quieter/);
});
