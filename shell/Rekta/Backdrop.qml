pragma ComponentBehavior: Bound

import QtQuick

// The backdrop of one screen: the colour `bg` (colour.md:3–19), and, unless it is to stay plain, the echo in the bottom
// right corner, `space-xl` from the right edge and from the top of the app bar. A picture takes the place of both: it
// covers the backdrop, scaled and cropped about its centre, never stretched or bordered (shell.md:154–156).
Rectangle {
    id: backdrop

    // Only `bg`, without the echo.
    property bool solid: false
    // The picture in place of `bg` and the echo, none while empty, and its size in pixels as stored, known before it is
    // read: nothing is read until it is.
    property url picture
    property size pictureSize
    // Its orientation turns it a quarter as it is shown: it is read in the turn it is stored in, then turned.
    property bool pictureTurned: false
    // Device pixels per logical pixel where the backdrop is shown.
    property real devicePixelRatio: 1
    readonly property bool pictured: picture.toString() !== ""
    // The picture is read only as large as it covers the backdrop in device pixels, never larger than the file; the GPU
    // scales the rest. Backdrops of the same size share one copy in Qt's image cache.
    readonly property size deviceSize: Qt.size(width * devicePixelRatio, height * devicePixelRatio)
    readonly property size decodeSize: pictureSize.width > 0 && pictureSize.height > 0 ? coverSize(pictureSize, pictureTurned ? Qt.size(deviceSize.height, deviceSize.width) : deviceSize) : Qt.size(0, 0)
    readonly property int pictureStatus: (pictureLoader.item as Image)?.status ?? Image.Null
    // Nothing is still to be read: the picture stands, has failed, or there is none.
    readonly property bool settled: !pictured || pictureStatus === Image.Ready || pictureStatus === Image.Error

    function coverSize(file: size, area: size): size {
        const scale = Math.min(1, Math.max(area.width / file.width, area.height / file.height));
        return Qt.size(Math.round(file.width * scale), Math.round(file.height * scale));
    }

    color: Tokens.color.bg

    Loader {
        active: !backdrop.solid && !backdrop.pictured

        sourceComponent: Echo {
            objectName: "echo"
            x: backdrop.width - Tokens.spaceXl - width
            y: backdrop.height - Tokens.appbarHeight - Tokens.spaceXl - height
        }
    }

    // Read off the GUI thread, drawn once and kept: nothing in it moves.
    Loader {
        id: pictureLoader

        anchors.fill: parent
        active: backdrop.pictured

        sourceComponent: Image {
            objectName: "picture"
            source: backdrop.decodeSize.width > 0 ? backdrop.picture : ""
            sourceSize: backdrop.decodeSize
            autoTransform: true
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            // Read again for another scale or size (Qt does so on every change of the window's scale), it stays drawn
            // until the new read stands.
            retainWhileLoading: true
        }
    }
}
