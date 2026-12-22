import QtQuick

// A 1px separator line, decorative only (colour.md: text-contrast-low is for hairlines, never text). It parts a menu's
// groups and stands as the app bar's edge where glass is the ground (layout.md:109–140); space and type part everything
// else. ponytail: the shell still draws it between the rows of a list, which have none in Rekta since 0.7.0 (:119–124).
Rectangle {
    implicitWidth: parent ? parent.width : 0
    implicitHeight: Geometry.hairline
    color: Tokens.color.textContrastLow
}
