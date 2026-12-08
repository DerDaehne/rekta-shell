pragma Singleton

import QtQml

// Kirigami's units, through which KWin's animation speed reaches QML: "instant" gives 1 ms.
QtObject {
    property int longDuration: 200
}
