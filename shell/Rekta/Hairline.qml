import QtQuick

// A 1px separator line, decorative only (colour.md: text-contrast-low is for hairlines, never text). It parts the rows of data
// and a menu's groups, and stands as the app bar's edge where glass is the ground (layout.md:101–119); space and type part
// everything else.
Rectangle {
    implicitWidth: parent ? parent.width : 0
    implicitHeight: Geometry.hairline
    color: Tokens.color.textContrastLow
}
