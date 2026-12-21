pragma ComponentBehavior: Bound

import QtQuick
import QtTest
import ClipboardCompositor
import Rekta
import Settings
import "../shell/services"

// The shell's clipboard history as the settings set it.
TestCase {
    id: testCase

    name: "ClipboardService"

    ClipboardCompositor {
        id: compositor
    }

    Toaster {
        id: toasts
    }

    Component {
        id: serviceComponent

        Clipboard {
            settings: Layers {}
            toaster: toasts
        }
    }

    // A watcher that is switched on finds this compositor, never a display of the machine.
    function init() {
        verify(compositor.start());
    }

    function cleanup() {
        compositor.stop();
    }

    function test_without_settings_the_history_is_off_and_reads_nothing() {
        const service = createTemporaryObject(serviceComponent, testCase) as Clipboard;
        compare(service.enabled, false);
        compare(service.watcher.enabled, false);
        compare(service.undoWindow, toasts.undoWindow);
    }

    function test_every_setting_reaches_the_history() {
        const service = createTemporaryObject(serviceComponent, testCase) as Clipboard;
        service.settings.userText = JSON.stringify({
            clipboardHistory: true,
            clipboardKeep: false,
            clipboardEntries: 7,
            clipboardPinned: 3,
            clipboardText: 1001,
            clipboardImage: 2002,
            clipboardBudget: 3003
        });
        compare(service.enabled, true);
        compare(service.watcher.enabled, true);
        compare(service.keepContent, false);
        compare(service.maxEntries, 7);
        compare(service.maxPinned, 3);
        compare(service.textLimit, 1001);
        compare(service.imageLimit, 2002);
        compare(service.budget, 3003);
        service.settings.userText = "";
        compare(service.enabled, false);
        compare(service.watcher.enabled, false);
    }
}
