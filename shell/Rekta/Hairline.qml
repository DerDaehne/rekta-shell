import QtQuick

// A 1px separator line, decorative only (colour.md: text-contrast-low is for hairlines, never text). It parts a menu's
// groups and stands as the app bar's edge where glass is the ground; space parts the rows of a list, space and type
// everything else (layout.md, "Lines only where they structure data").
Rectangle {
    implicitWidth: parent ? parent.width : 0
    implicitHeight: Geometry.hairline
    color: Tokens.color.textContrastLow
}
