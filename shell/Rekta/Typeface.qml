pragma Singleton
import QtQuick

// Rekta sets Figtree's "ss02" (I with serifs, l with a tail, a slashed zero) on every text and adds tabular figures to
// it (typography.md:266–278, rekta.css:39). Qt's font.features replaces the whole set, so each text takes its list from here.
QtObject {
    readonly property var features: ({ "ss02": 1 })
    readonly property var tabular: ({ "ss02": 1, "tnum": 1 })
}
