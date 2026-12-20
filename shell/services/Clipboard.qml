import QtQml
import Rekta
import RektaShell.Clipboard
import Settings

// The clipboard history, set by the settings and the toaster's undo window; the history decides nothing about itself.
ClipboardHistory {
    required property Layers settings
    required property Toaster toaster

    enabled: settings.value("clipboardHistory")
    keepContent: settings.value("clipboardKeep")
    maxEntries: settings.value("clipboardEntries")
    maxPinned: settings.value("clipboardPinned")
    textLimit: settings.value("clipboardText")
    imageLimit: settings.value("clipboardImage")
    budget: settings.value("clipboardBudget")
    undoWindow: toaster.undoWindow
}
