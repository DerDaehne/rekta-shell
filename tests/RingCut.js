.pragma library

// The shown focus rings in an item's subtree (a FocusRing has `shown` and a border).
function rings(item) {
    const found = [];
    for (const child of item.children) {
        if (child.shown !== undefined && child.border !== undefined && child.visible)
            found.push(child);
        else
            found.push(...rings(child));
    }
    return found;
}

// How far a focus ring stands outside the clipping ancestors of the item that carries it, as the widest cut over every
// shown ring in the item and every clipping ancestor of each: { left, top, right, bottom } in px, each 0 when that
// side is whole. An item clips only with `clip: true`.
function cut(item) {
    const worst = { left: 0, top: 0, right: 0, bottom: 0 };
    for (const ring of rings(item)) {
        const own = ring.mapToItem(null, 0, 0);
        for (let up = ring.parent; up; up = up.parent) {
            if (up.clip === true)
                widen(worst, own, ring, up);
        }
    }
    return worst;
}

function widen(worst, own, ring, clipper) {
    const at = clipper.mapToItem(null, 0, 0);
    worst.left = Math.max(worst.left, at.x - own.x);
    worst.top = Math.max(worst.top, at.y - own.y);
    worst.right = Math.max(worst.right, own.x + ring.width - (at.x + clipper.width));
    worst.bottom = Math.max(worst.bottom, own.y + ring.height - (at.y + clipper.height));
}

// The first side of `cutBy` (from cut()) that a clipping ancestor takes more than a pixel of, or "" when the ring is
// whole; under a pixel is antialiasing.
function side(cutBy) {
    return ["left", "top", "right", "bottom"].find(name => cutBy[name] > 1) ?? "";
}
