.pragma library

// Places what `item` holds now rather than at the next frame, so that it can be measured where it lands: every positioner
// in it, the innermost first, as an inner one's height is what the outer one needs.
function now(item) {
    item.children.forEach(child => now(child));
    if (typeof item.forceLayout === "function")
        item.forceLayout();
}
