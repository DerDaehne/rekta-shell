import QtQuick
import Rekta

// A hint of this app, which a screen reader finds as well; one without words is nothing to read.
Hint {
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    Accessible.ignored: text === ""
}
