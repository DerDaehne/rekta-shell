.pragma library

// Where the windows of a small screen stand under each arrangement of TilingLayer, as the script that tiles places them:
// the first window leads, the others share the rest.

// How many windows a small screen shows.
const count = 4;

// Windows that lie freely, as shares of the screen: {x, y, width, height}. The first two leave the trailing side of the
// ground in sight, where its tile print lies.
const loose = [
    { x: 0.04, y: 0.06, width: 0.48, height: 0.6 },
    { x: 0.2, y: 0.28, width: 0.42, height: 0.6 },
    { x: 0.5, y: 0.46, width: 0.34, height: 0.46 },
    { x: 0.62, y: 0.08, width: 0.34, height: 0.42 }
];

const arrangements = {
    left: (area, gap) => led(parts(area, 2, gap, false), gap),
    top: (area, gap) => led(parts(area, 2, gap, true), gap),
    columns: (area, gap) => parts(area, count, gap, false),
    halves: (area, gap) => halved(area, count, gap)
};

// The boxes of the windows on a screen of `width` and `height`, with `gaps` in px between them and at its edges
// ({between, left, right, top, bottom}). A value there is no arrangement for shows one window alone, which fills the
// screen under every arrangement; the others have no box.
function boxes(value, width, height, gaps) {
    if (value === "free")
        return loose.map(share => ({ x: share.x * width, y: share.y * height, width: share.width * width, height: share.height * height }));
    const area = { x: gaps.left, y: gaps.top, width: width - gaps.left - gaps.right, height: height - gaps.top - gaps.bottom };
    return (arrangements[value] ?? alone)(area, gaps.between);
}

function alone(area) {
    return [area];
}

function led([first, rest], gap) {
    return [first, ...parts(rest, count - 1, gap, true)];
}

// Each window halves the place of the one before it, across its longer side.
function halved(area, windows, gap) {
    if (windows === 1)
        return [area];
    const [first, rest] = parts(area, 2, gap, area.width < area.height);
    return [first, ...halved(rest, windows - 1, gap)];
}

// `area` cut into `many` equal parts, one below the other or side by side.
function parts(area, many, gap, below) {
    const width = below ? area.width : (area.width - (many - 1) * gap) / many;
    const height = below ? (area.height - (many - 1) * gap) / many : area.height;
    return Array.from({ length: many }, (_, k) => ({
        x: area.x + (below ? 0 : k * (width + gap)),
        y: area.y + (below ? k * (height + gap) : 0),
        width: width,
        height: height
    }));
}
