pragma Singleton

import QtQml

// KWin's workspace as far as the layout reads it: the window that has the keyboard.
QtObject {
    property var activeWindow: null
}
