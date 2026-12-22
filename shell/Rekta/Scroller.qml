import QtQuick

// A scroller of Rekta's: while someone scrolls it, its items and its end answer (Elastic). It stops at its ends; only the
// answer goes past them.
Flickable {
    id: scroller

    readonly property alias elastic: answering

    boundsBehavior: answering.bounds
    boundsMovement: answering.stop

    Elastic {
        id: answering

        view: scroller
    }
}
