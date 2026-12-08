.pragma library

// Each of `windows` has isOn(screen), minimized, onAllDesktops, desktops (ids), lastActivated (ms, 0 when never seen
// activated) and stackingOrder.

// Whether a window stands on `screen` and on `desktop`, minimised or not.
function standsOn(window, screen, desktop) {
    return window.isOn(screen) && (window.onAllDesktops || window.desktops.includes(desktop));
}

// The window in front on `screen`: the one last activated there that is not minimised and stands on `desktop`. It
// stays in front while another screen or a surface of the shell has the keyboard; only another window activated on
// the same screen takes its place.
function windowOn(windows, screen, desktop) {
    return windows.filter(window => standsOn(window, screen, desktop) && !window.minimized)
        .reduce((front, window) => front === null || window.lastActivated > front.lastActivated ? window : front, null);
}

// The windows, the one used last first. After the shell starts only the active window has a time; the others follow in
// stacking order, the topmost first.
function lastUsedFirst(windows) {
    return windows.slice().sort((a, b) => (b.lastActivated - a.lastActivated) || (b.stackingOrder - a.stackingOrder));
}

// The `count` windows used last on `screen` and `desktop`, minimised ones too, the one used last first.
function recentOn(windows, screen, desktop, count) {
    return lastUsedFirst(windows.filter(window => standsOn(window, screen, desktop))).slice(0, count);
}
