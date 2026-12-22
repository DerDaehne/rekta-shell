pragma Singleton

import QtQuick

// What turns round on its way starts at once, from where it stands, on the curve of its new direction (motion.md,
// "Turning round"; rekta.js timeFor()).
QtObject {
    // Of the time a whole way takes, the share that is left of it, duration-press at least and never longer than the
    // whole way; none without motion.
    function timeFor(time: real, share: real): real {
        return Math.min(time, Math.max(Tokens.durationPress, time * Math.max(0, share)));
    }
}
