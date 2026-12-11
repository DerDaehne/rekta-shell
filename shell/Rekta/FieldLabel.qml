import QtQuick

// The label above a field's control: xs semibold in text-contrast-high (rekta.css:428).
Text {
    textFormat: Text.PlainText
    font.family: Tokens.fontSans
    font.features: Typeface.features
    font.pixelSize: Tokens.fontSizeXs
    font.weight: Tokens.fontWeightSemibold
    color: Tokens.color.textContrastHigh
}
