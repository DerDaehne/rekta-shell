import QtQuick
import QtQuick.Window
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami
import Rekta

// KWin's window switcher as Rekta's recent stack, over the whole screen it opens on: KWin keeps the windows in focus
// order, moves the focus with the key that called it up and the wheel, chooses on its release and closes on Escape; the
// stack draws them, moves the focus with the arrows and chooses on Enter or a press.
KWin.TabBoxSwitcher {
    id: switcher

    // KWin cannot close it from here; choosing the window that already has the keyboard changes nothing.
    // ponytail: with no window active a click on the shading does nothing; Escape still closes.
    function dismiss() {
        const active = KWin.Workspace.activeWindow;
        const row = active ? stack.indexOf(active.internalId) : -1;
        if (row >= 0)
            model.activate(row);
    }

    onAboutToShow: stack.appear()

    // TabBoxSwitcher takes one child, the window, so these stand as properties.
    readonly property ShellLook look: ShellLook {}
    // KWin hands its animation speed to QML only through Kirigami's units, which turn "instant" into 1 ms.
    readonly property Binding motion: Binding {
        target: Prefs
        property: "systemReducedMotion"
        value: Kirigami.Units.longDuration <= 1
    }

    item: Window {
        x: switcher.screenGeometry.x
        y: switcher.screenGeometry.y
        width: switcher.screenGeometry.width
        height: switcher.screenGeometry.height
        // Nothing when no window runs: KWin then has nothing to switch to.
        visible: switcher.visible && stack.count > 0
        flags: Qt.Popup | Qt.FramelessWindowHint
        color: "transparent"
        // KWin's blur reads this name on an internal window as it maps; any value blurs all of it (blur.cpp:303–306,
        // :461–464). Under less transparency nothing blurs behind the shading (rekta.css:1658, :1663).
        property var kwin_blur: Tokens.reducedTransparency ? undefined : true
        opacity: stack.surfaceOpacity

        RecentStack {
            id: stack
            objectName: "stack"

            anchors.fill: parent
            focus: true
            surfaceFades: true
            model: switcher.model
            preview: thumbnail
            iconPicture: programIcon
            Binding on currentIndex {
                value: switcher.currentIndex
            }
            onCurrentIndexChanged: switcher.currentIndex = currentIndex
            onChosen: index => switcher.model.activate(index)
            onDismissed: switcher.dismiss()
        }

        Component {
            id: thumbnail

            KWin.WindowThumbnail {
                property var window
                readonly property size pictureSize: Qt.size(implicitWidth, implicitHeight)

                wId: window
            }
        }

        Component {
            id: programIcon

            Kirigami.Icon {}
        }
    }
}
