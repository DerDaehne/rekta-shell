import QtQml

// KWin's TabBoxSwitcher as the recent stack's layout uses it: the window it shows, the model and the window in focus.
QtObject {
    property var item: null
    property var model: null
    property int currentIndex: 0
    property rect screenGeometry: Qt.rect(0, 0, 800, 600)
    property bool visible: false

    signal aboutToShow
}
