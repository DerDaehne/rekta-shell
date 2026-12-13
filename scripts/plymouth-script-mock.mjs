// Runs a generated Plymouth theme script without Plymouth, against stand-ins for the parts of its script library the
// theme uses (Window, Sprite, Image, Math, Plymouth). The script is written in the subset that Plymouth's language and
// JavaScript both read, so it runs as it stands apart from `fun`, `NULL` and `#` comments.
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const asJavaScript = (script) =>
	script
		.replace(/^\s*#.*$/gm, '')
		.replace(/\bfun\s*(\w*)\s*\(([^)]*)\)\s*\{/g, (_, name, args) => `function ${name}(${args}) { var local = {};`)
		.replace(/\bNULL\b/g, 'null');

class FakeImage {
	constructor(width, height, file) {
		Object.assign(this, { width, height, file });
	}

	GetWidth() {
		return this.width;
	}

	GetHeight() {
		return this.height;
	}

	Scale(width, height) {
		return new FakeImage(width, height, this.file);
	}
}

// A PNG's size, from its header.
export function pngSize(file) {
	const header = readFileSync(file);
	return { width: header.readUInt32BE(16), height: header.readUInt32BE(20) };
}

// `directory` holds the theme's pictures; `logo` is {file, width, height} for a logo the script may find, or null;
// `displays` are the screens {width, height}, as Plymouth lists them (it centres them over each other at first).
export function runTheme({ directory, logoFile, logo = null, displays }) {
	const sprites = [];
	const screens = displays.map((d) => ({ ...d, x: 0, y: 0 }));
	const state = { sprites, screens, background: [], refresh: null, refreshRate: null, errors: [] };
	const images = (file) => {
		if (logo && file === logo.file) return new FakeImage(logo.width, logo.height, file);
		try {
			return new FakeImage(...Object.values(pngSize(`${directory}/${file}`)), file);
		} catch {
			return null;
		}
	};
	const window = {
		GetWidth: (i) => screens[i]?.width ?? null,
		GetHeight: (i) => screens[i]?.height ?? null,
		GetX: (i) => screens[i]?.x ?? null,
		GetY: (i) => screens[i]?.y ?? null,
		SetX: (i, value) => { if (screens[i]) screens[i].x = value; },
		SetY: (i, value) => { if (screens[i]) screens[i].y = value; },
		SetBackgroundTopColor: (...rgb) => state.background.push(['top', ...rgb]),
		SetBackgroundBottomColor: (...rgb) => state.background.push(['bottom', ...rgb]),
	};
	const Sprite = (image) => {
		const sprite = {
			image: image ?? null, x: 0, y: 0, z: 0, opacity: 1,
			SetImage(value) { this.image = value; },
			SetX(value) { this.x = value; },
			SetY(value) { this.y = value; },
			SetOpacity(value) { this.opacity = value; },
			SetPosition(x, y, z) { Object.assign(this, { x, y, z }); },
		};
		sprites.push(sprite);
		return sprite;
	};
	const context = {
		logo_file: logoFile,
		Window: window,
		Sprite,
		Image: images,
		Math: Object.assign(Object.create(Math), { Int: Math.trunc, Clamp: (v, lo, hi) => Math.min(hi, Math.max(lo, v)), Min: Math.min, Max: Math.max }),
		Plymouth: { SetRefreshFunction: (f) => (state.refresh = f), SetRefreshRate: (rate) => (state.refreshRate = rate) },
	};
	const script = readFileSync(`${directory}/${directory.split('/').pop()}.script`, 'utf8');
	runInNewContext(asJavaScript(script), context);
	state.context = context;
	state.frames = (count) => { for (let i = 0; i < count; i++) state.refresh(); };
	return state;
}
