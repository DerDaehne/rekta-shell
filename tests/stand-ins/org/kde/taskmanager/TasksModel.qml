import QtQuick

// libtaskmanager's TasksModel as far as Windows names it: a model of no windows, with the modes Windows sets.
ListModel {
    enum GroupMode {
        GroupDisabled
    }

    enum SortMode {
        SortLastActivated
    }

    property int groupMode
    property int sortMode

    function makeModelIndex(row: int): int {
        return row;
    }

    function requestActivate(index: int) {
    }

    function requestToggleMinimized(index: int) {
    }
}
