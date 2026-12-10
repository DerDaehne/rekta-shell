import QtQuick

// A key's name is written, not drawn as a keycap: meta size, semibold, text-contrast-high, no frame and no fill
// (rekta.css:1104; navigation.md, "Writing a key").
TextRole {
    font.pixelSize: Tokens.fontSizeMeta
    font.weight: Tokens.fontWeightSemibold
    lineHeightFactor: Geometry.keyLineHeight
    color: Tokens.color.textContrastHigh
}
