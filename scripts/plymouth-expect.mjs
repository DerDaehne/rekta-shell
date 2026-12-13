// What Rekta's rule for the start of a device puts where (docs/data.md, "At the start of a device"; rekta.css,
// .rk-busy-large--start), worked out from the tokens alone, for the tests of the Plymouth themes. Plymouth's own rule
// for a logo (middle at 0.382 of the height, two-step/plugin.c:523–524) is the one number that is not Rekta's.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

export const LOGO_CENTRE = 0.382;

export function readTokens(distDir) {
	return JSON.parse(readFileSync(join(distDir, 'rekta.tokens.json'), 'utf8'));
}

export const roundHalfUp = (value) => Math.floor(value + 0.5);

// The place of everything on one screen; `logo` is {width, height} or null, `word` the picture of the word at nav's top size.
export function expectedLayout(tokens, { width, height, logo, word }) {
	const { spacing, breakpoint, motion, typography } = tokens;
	const nav = typography['font-size-nav'];
	const size = Math.min(nav.max, Math.max(nav.min, nav.viewport * width));
	const box = typography['line-height-nav'] * size;
	const wide = width >= breakpoint['bp-sideways-scroll-min'] && height > breakpoint['bp-short-height'];
	const padding = wide ? spacing['space-xl'] : spacing['space-m'];
	const wordTop = height - padding - box;
	// Plymouth's two-step puts a logo in whole pixels, cutting (plugin.c:523–524): height * 382 / 1000 - h / 2.
	const logoTop = logo ? Math.trunc(height * 382 / 1000) - Math.trunc(logo.height / 2) : null;
	const markBottom = logo ? logoTop + logo.height : LOGO_CENTRE * height;
	const scale = size / nav.max;
	return {
		wordTop,
		wordBottom: wordTop + box,
		wordWidth: roundHalfUp(word.width * scale),
		wordHeight: roundHalfUp(word.height * scale),
		markBottom,
		lineMiddle: (markBottom + wordTop) / 2,
		lineTop: (markBottom + wordTop) / 2 - spacing['space-s'] / 2,
		trackX: (1 - motion['busy-large-track']) / 2 * width,
		trackWidth: motion['busy-large-track'] * width,
		logoX: logo ? Math.trunc((width - logo.width) / 2) : null,
		logoTop,
	};
}

// The segment at a time in ms, as shares of the track (BusySegment.qml: x = position × width, width = busy-segment).
export function expectedSegment(tokens, ms) {
	const { motion } = tokens;
	const cycle = ms % motion['duration-busy'];
	const left = motion['busy-from'] + (motion['busy-to'] - motion['busy-from']) * cycle / motion['duration-busy'];
	return { left, right: left + motion['busy-segment'] };
}
