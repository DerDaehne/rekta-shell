import QtQuick

// libtaskmanager's TasksModel as far as Windows names it: a model of the windows a test appends, with the modes Windows
// sets, which records the requests it gets.
ListModel {
    enum GroupMode {
        GroupDisabled
    }

    enum SortMode {
        SortLastActivated
    }

    property int groupMode
    property int sortMode
    // The rows asked to come to the front and to toggle minimised, in order.
    property var activated: []
    property var toggled: []

    function makeModelIndex(row: int): int {
        return row;
    }

    function requestActivate(index: int) {
        activated = activated.concat([index]);
    }

    function requestToggleMinimized(index: int) {
        toggled = toggled.concat([index]);
    }

    objectName: "tasks"
    // Rows hold what libtaskmanager's roles give: dates, rects and lists.
    dynamicRoles: true
}
