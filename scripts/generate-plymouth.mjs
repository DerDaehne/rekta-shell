#!/usr/bin/env node
// Writes the Plymouth themes rekta (dark) and rekta-light from Rekta Design's tokens: a .plymouth and a .script each,
// and the pictures the script shows (the word, the line's ink).
//   node scripts/generate-plymouth.mjs <rekta-design dist dir> <figtree-300.ttf> <rekta.script.in> <output dir>
// Needs ImageMagick (magick) on the PATH for the pictures. Every measure comes from Rekta Design; what Plymouth decides
// (where a logo stands, how fast the script is called) is named below with its source in Plymouth.
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { basename, join } from 'node:path';
import { fileURLToPath } from 'node:url';

// Plymouth's own rule for a screen without panel data: the logo's middle stands at this share of the height, centred
// across (src/plugins/splash/two-step/plugin.c:523–524, plymouth 26.134.222). Without a logo the free area ends there.
const LOGO_CENTRE = 0.382;
// How often Plymouth calls the script's refresh function; the script counts frames, so the line's pace is this and Rekta's
// duration. Plymouth's own default is 50 (src/plugins/splash/script/plugin.c:68–69).
const REFRESH_RATE = 60;
// The logo the firmware left, exported by the kernel (the same file two-step reads, plugin.c:1349–1353). Plymouth's
// script plugin has no function for it, but Image() joins the name to the theme's image directory unchecked
// (src/plugins/splash/script/script-lib-image.c:69), so ../ reach the root from an image directory up to LEVELS_UP deep and no deeper: the packaging must keep it shallower.
// ponytail: undocumented; if Plymouth checks the path the theme shows no logo, the case of a machine without one. Upgrade: a
// function in Plymouth's script plugin, or two-step.
const LOGO_FILE = 'sys/firmware/acpi/bgrt/image';
const LEVELS_UP = 12;
// Where the packaging puts the themes; Fedora's place, which the NixOS module and the RPM rewrite as their layouts need.
const THEME_DIR = '/usr/share/plymouth/themes';

const THEMES = [
	{ name: 'rekta', colours: 'dark', description: 'The start of a device in Rekta, dark: the firmware\'s logo, the word rekta and the large busy line' },
	{ name: 'rekta-light', colours: 'light', description: 'The start of a device in Rekta, light: the firmware\'s logo, the word rekta and the large busy line' },
];
// The firmware's logo has a black ground of its own that the script cannot make see-through, so with a logo the ground
// is Rekta's black one in both themes (colour.md, "The black ground").
const LOGO_COLOURS = 'black';

const REQUIRED = {
	spacing: ['space-s', 'space-m', 'space-xl'],
	breakpoint: ['bp-sideways-scroll-min', 'bp-short-height'],
	motion: ['busy-large-track', 'busy-segment', 'busy-from', 'busy-to', 'duration-busy'],
	typography: ['font-size-nav', 'line-height-nav', 'font-weight-light', 'font-ascent', 'font-descent'],
};

function expectTokens(tokens) {
	const nav = tokens.typography?.['font-size-nav'];
	for (const key of ['min', 'max', 'viewport']) {
		if (!Number.isFinite(nav?.[key])) throw new Error(`typography.font-size-nav.${key} is missing`);
	}
	for (const [group, names] of Object.entries(REQUIRED)) {
		for (const name of names.filter((n) => n !== 'font-size-nav')) {
			if (!Number.isFinite(tokens[group]?.[name])) throw new Error(`${group}.${name} is missing`);
		}
	}
	for (const theme of [...THEMES.map((t) => t.colours), LOGO_COLOURS]) {
		for (const colour of ['bg', 'text-primary']) {
			if (!/^#[0-9a-f]{6}$/i.test(tokens.themes?.[theme]?.[colour] ?? '')) throw new Error(`themes.${theme}.${colour} is missing`);
		}
	}
}

// Plymouth reads a colour as a share and cuts it to a whole number of 255ths, so half a step keeps each channel whole.
function groundColour(hex) {
	const channels = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
	return channels.map((value) => `${(value + 0.5) / 255}`).join(', ');
}

function values(tokens) {
	const { spacing, breakpoint, motion, typography } = tokens;
	const nav = typography['font-size-nav'];
	return {
		SPACE_S: spacing['space-s'],
		SPACE_M: spacing['space-m'],
		SPACE_XL: spacing['space-xl'],
		BREAKPOINT_WIDE_WIDTH: breakpoint['bp-sideways-scroll-min'],
		BREAKPOINT_WIDE_HEIGHT: breakpoint['bp-short-height'],
		BUSY_LARGE_TRACK: motion['busy-large-track'],
		BUSY_SEGMENT: motion['busy-segment'],
		BUSY_FROM: motion['busy-from'],
		BUSY_TO: motion['busy-to'],
		DURATION_BUSY: motion['duration-busy'],
		NAV_MIN: nav.min,
		NAV_MAX: nav.max,
		NAV_VIEWPORT: nav.viewport,
		LINE_HEIGHT_NAV: typography['line-height-nav'],
		LOGO_CENTRE,
		REFRESH_RATE,
	};
}

function fill(template, replacements) {
	const unknown = [...template.matchAll(/@([A-Z_]+)@/g)].map((m) => m[1]).filter((name) => !(name in replacements));
	if (unknown.length) throw new Error(`the template names ${[...new Set(unknown)].join(', ')}, which nothing sets`);
	const unused = Object.keys(replacements).filter((name) => !template.includes(`@${name}@`));
	if (unused.length) throw new Error(`the template does not use ${unused.join(', ')}`);
	return template.replace(/@([A-Z_]+)@/g, (_, name) => String(replacements[name]));
}

function script(tokens, template, theme) {
	const colours = tokens.themes;
	const replacements = {
		...values(tokens),
		GROUND_PLAIN: groundColour(colours[theme.colours].bg),
		GROUND_LOGO: groundColour(colours[LOGO_COLOURS].bg),
	};
	return `# Generated by scripts/generate-plymouth.mjs from ${tokens.name} ${tokens.version}. Do not edit.\n${fill(template, replacements)}`;
}

function descriptor(theme) {
	const up = '../'.repeat(LEVELS_UP);
	return [
		'[Plymouth Theme]',
		`Name=${theme.name}`,
		`Description=${theme.description}`,
		'ModuleName=script',
		'',
		'[script]',
		`ImageDir=${THEME_DIR}/${theme.name}`,
		`ScriptFile=${THEME_DIR}/${theme.name}/${theme.name}.script`,
		'',
		'[script-env-vars]',
		`logo_file=${up}${LOGO_FILE}`,
		'',
	].join('\n');
}

// The word at the largest size of its stage, in the line box Rekta sets (line-height-nav of the size): the text starts
// at the box's left edge on the baseline the font's metrics give; the script scales it down to the screen's size.
function wordImage(tokens, font, ink, file) {
	const { typography } = tokens;
	const size = typography['font-size-nav'].max;
	const box = typography['line-height-nav'] * size;
	const baseline = ((typography['line-height-nav'] - (typography['font-ascent'] + typography['font-descent'])) / 2 + typography['font-ascent']) * size;
	const common = ['-font', font, '-pointsize', String(size)];
	const advance = Number(execFileSync('magick', [...common, 'label:rekta', '-format', '%w', 'info:'], { encoding: 'utf8' }));
	execFileSync('magick', [
		'-size', `${advance}x${Math.round(box)}`, 'xc:none', ...common, '-fill', ink, '-annotate', `+0+${baseline}`, 'rekta',
		'-strip', '-define', 'png:exclude-chunks=date,time', `PNG32:${file}`,
	]);
}

function lineImage(ink, file) {
	execFileSync('magick', ['-size', '1x1', `xc:${ink}`, '-strip', '-define', 'png:exclude-chunks=date,time', `PNG32:${file}`]);
}

function pictures(tokens, font, theme, directory) {
	const ink = tokens.themes[theme.colours]['text-primary'];
	const logoInk = tokens.themes[LOGO_COLOURS]['text-primary'];
	wordImage(tokens, font, ink, join(directory, 'word.png'));
	lineImage(ink, join(directory, 'line.png'));
	wordImage(tokens, font, logoInk, join(directory, 'word-logo.png'));
	lineImage(logoInk, join(directory, 'line-logo.png'));
}

export function generate(distDir, fontFile, templateFile, outputDir) {
	const tokens = JSON.parse(readFileSync(join(distDir, 'rekta.tokens.json'), 'utf8'));
	expectTokens(tokens);
	if (basename(fontFile) !== `figtree-${tokens.typography['font-weight-light']}.ttf`) {
		throw new Error(`${basename(fontFile)} is not Figtree at the light weight ${tokens.typography['font-weight-light']}`);
	}
	const template = readFileSync(templateFile, 'utf8');
	for (const theme of THEMES) {
		const directory = join(outputDir, theme.name);
		const text = script(tokens, template, theme);
		mkdirSync(directory, { recursive: true });
		writeFileSync(join(directory, `${theme.name}.plymouth`), descriptor(theme));
		writeFileSync(join(directory, `${theme.name}.script`), text);
		pictures(tokens, fontFile, theme, directory);
	}
}

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
	const [distDir, fontFile, templateFile, outputDir] = process.argv.slice(2);
	if (!outputDir) {
		console.error('usage: generate-plymouth.mjs <rekta-design dist dir> <figtree-300.ttf> <rekta.script.in> <output dir>');
		process.exitCode = 2;
	} else {
		try {
			generate(distDir, fontFile, templateFile, outputDir);
		} catch (error) {
			console.error(`generate-plymouth: ${error.message}. Map the new tokens in scripts/generate-plymouth.mjs.`);
			process.exitCode = 1;
		}
	}
}
