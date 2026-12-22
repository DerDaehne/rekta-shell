#!/usr/bin/env node
// Writes the sound theme rekta from Rekta Design's recipe (docs/sound.md, "The tone"): a WAV file per figure, the names
// programs ask for it by, and what stays silent.
//   node scripts/generate-sounds.mjs <rekta-design dist dir> <output dir>
import { mkdirSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const RATE = 48000;
// The family's one level under the recipe's own, which is about as loud as speech; Rekta leaves how far to the ear
// (sound.md, "One level, one switch"). This is what the maintainer heard as he chose the voice.
export const LEVEL = 0.3;

// The file of each figure, by the sound's name in the XDG sound naming specification. libcanberra looks for a name cut
// at its last dash next, so "message" answers "message-new-email" too. A figure without a file has no surface yet.
const FILES = { notification: 'message', critical: 'message-attention', refusal: 'dialog-error', volume: 'audio-volume-change' };
// The name of the quieter form, as the shell asks for it: any other theme answers it with the name before "-quiet".
const QUIET_FILES = { notification: 'message-new-instant-quiet', critical: 'message-attention-quiet', refusal: 'dialog-error-quiet' };
const NOT_YET = ['screenshot'];
// The same figure under more names: a bell says no; an alarm and a call arrive.
const ALIASES = {
	bell: 'dialog-error', alarm: 'message', phone: 'message',
	// The names in use whose quiet form the cut at the last dash would lose.
	'message-quiet': 'message-new-instant-quiet', 'message-new-email-quiet': 'message-new-instant-quiet',
	'alarm-clock-elapsed-quiet': 'message-new-instant-quiet', 'phone-incoming-call-quiet': 'message-new-instant-quiet',
	'bell-quiet': 'dialog-error-quiet', 'bell-window-system-quiet': 'dialog-error-quiet',
	'dialog-error-serious-quiet': 'dialog-error-quiet', 'dialog-error-critical-quiet': 'dialog-error-quiet',
};
// libcanberra asks the theme freedesktop for every name a theme lacks, inherited or not (sound-theme-spec.c,
// load_theme_data), so each name it has is silenced here. Its audio-channel and audio-test sounds stay: they are the
// speaker test's.
const SILENT = [
	'camera', 'complete', 'device', 'dialog', 'message-sent', 'network', 'phone-outgoing', 'power', 'screen-capture', 'service', 'suspend', 'trash', 'window',
];

function envelope({ peak, floor, attack, decay }, ms) {
	if (ms <= attack) return floor * (peak / floor) ** (ms / attack);
	return peak * (floor / peak) ** ((ms - attack) / (decay - attack));
}

function tone(recipe, note, ms) {
	const waves = recipe.partials.map(([multiple, share]) => share * Math.sin((2 * Math.PI * recipe.base * note * multiple * ms) / 1000));
	return envelope(recipe, ms) * waves.reduce((sum, wave) => sum + wave, 0);
}

export function samples(recipe, notes, level) {
	const length = Math.max(...notes.map(([start]) => start)) + recipe.decay;
	return Float64Array.from({ length: Math.round((length * RATE) / 1000) }, (_, i) => {
		const now = (i * 1000) / RATE;
		const sounding = notes.filter(([start]) => now >= start && now <= start + recipe.decay);
		return level * sounding.reduce((sum, [start, note]) => sum + tone(recipe, note, now - start), 0);
	});
}

// 16-bit mono PCM; its header is 44 bytes.
function wav(values) {
	const file = Buffer.alloc(44 + values.length * 2);
	file.write('RIFF', 0);
	file.writeUInt32LE(36 + values.length * 2, 4);
	file.write('WAVEfmt ', 8);
	file.writeUInt32LE(16, 16);
	file.writeUInt16LE(1, 20);
	file.writeUInt16LE(1, 22);
	file.writeUInt32LE(RATE, 24);
	file.writeUInt32LE(RATE * 2, 28);
	file.writeUInt16LE(2, 32);
	file.writeUInt16LE(16, 34);
	file.write('data', 36);
	file.writeUInt32LE(values.length * 2, 40);
	values.forEach((value, i) => file.writeInt16LE(Math.round(value * 32767), 44 + i * 2));
	return file;
}

// The factor each event sounds quieter by in some situation. One file holds one, so two different ones stop here.
function quietFactor(event, factors) {
	const quieter = [...new Set(Object.values(factors ?? {}).filter((factor) => factor > 0 && factor !== 1))];
	if (quieter.length > 1) throw new Error(`sound.silence.${event} has ${quieter.length} quieter factors (${quieter.join(', ')}), a file holds one`);
	if (quieter.length === 1 && !(event in QUIET_FILES)) throw new Error(`sound.silence.${event} is quieter by ${quieter[0]}, which has no file`);
	if (quieter.length === 0 && event in QUIET_FILES) throw new Error(`sound.silence.${event} is never quieter, but has a file for it`);
	return quieter[0];
}

const INDEX = `[Sound Theme]
Name=Rekta
Comment=The sound family of Rekta Design; everything else is silent
Directories=stereo
Example=message

[stereo]
OutputProfile=stereo
`;

export function generate(distDir, outputDir) {
	const recipe = JSON.parse(readFileSync(join(distDir, 'rekta.tokens.json'), 'utf8')).sound;
	const directory = join(outputDir, 'stereo');
	const unmapped = Object.keys(recipe.figures).filter((event) => !(event in FILES) && !NOT_YET.includes(event));
	if (unmapped.length > 0) throw new Error(`no file for the figure(s) ${unmapped.join(', ')}`);
	rmSync(directory, { recursive: true, force: true });
	mkdirSync(directory, { recursive: true });
	writeFileSync(join(outputDir, 'index.theme'), INDEX);
	for (const [event, name] of Object.entries(FILES)) {
		const { notes } = recipe.figures[event];
		writeFileSync(join(directory, `${name}.wav`), wav(samples(recipe, notes, LEVEL)));
		const factor = quietFactor(event, recipe.silence[event]);
		if (factor) writeFileSync(join(directory, `${QUIET_FILES[event]}.wav`), wav(samples(recipe, notes, LEVEL * factor)));
	}
	for (const [alias, name] of Object.entries(ALIASES)) symlinkSync(`${name}.wav`, join(directory, `${alias}.wav`));
	for (const name of SILENT) writeFileSync(join(directory, `${name}.disabled`), '');
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
	const [distDir, outputDir] = process.argv.slice(2);
	if (!outputDir) {
		console.error('usage: generate-sounds.mjs <rekta-design dist dir> <output dir>');
		process.exitCode = 2;
	} else {
		try {
			generate(distDir, outputDir);
		} catch (error) {
			console.error(`generate-sounds: ${error.message}. Map the new recipe in scripts/generate-sounds.mjs.`);
			process.exitCode = 1;
		}
	}
}
