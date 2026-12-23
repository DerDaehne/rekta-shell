import QtQml
import RektaShell.Clipboard
import Settings

// The clipboard history, set by the settings; the history decides nothing about itself.
ClipboardHistory {
    required property Layers settings

    enabled: settings.value("clipboardHistory")
    keepContent: settings.value("clipboardKeep")
    maxEntries: settings.value("clipboardEntries")
    maxPinned: settings.value("clipboardPinned")
    textLimit: settings.value("clipboardText")
    imageLimit: settings.value("clipboardImage")
    budget: settings.value("clipboardBudget")
}
