.pragma library

// Rekta's ease-landing, a cubic-bezier through (x1, y1) and (x2, y2) given as Qt's curve [x1, y1, x2, y2, 1, 1]: where a
// motion stands when `share` of its time has passed.
function at(share, curve) {
    const [x1, y1, x2, y2] = curve;
    const point = (a, b, t) => 3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t;
    let low = 0;
    let high = 1;
    for (let i = 0; i < 40; i++) {
        const mid = (low + high) / 2;
        if (point(x1, x2, mid) < share)
            low = mid;
        else
            high = mid;
    }
    return point(y1, y2, (low + high) / 2);
}
