.pragma library

// What a start place showed in each frame a window drew: a picture a check after a change cannot take, since a frame
// that came and went in between is exactly what it misses.

// Takes a snapshot after every frame `window` swaps, until stop() is called. `snapshot` runs on the GUI thread.
function record(window, snapshot) {
    const frames = [];
    const take = () => frames.push(snapshot());
    window.frameSwapped.connect(take);
    return {
        frames,
        stop: () => window.frameSwapped.disconnect(take)
    };
}

// How far the shown sections reach, from the start's leading edge.
function reachOf(sections) {
    return Math.max(...sections.filter(section => section.visible).map(section => section.x + section.width));
}

// The frames that drew a section past `limit`, as text.
function pastTheLimit(frames) {
    return frames.filter(frame => frame.reach > frame.limit).map(frame => `${frame.reach} past ${frame.limit}`);
}
