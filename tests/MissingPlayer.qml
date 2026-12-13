import QtQuick
// qmllint disable import
import org.example.missing as Missing

// A player file whose module is not installed: it cannot load, in any environment.
Item {
    Missing.Player {}
}
