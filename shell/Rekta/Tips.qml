pragma Singleton
import QtQuick

// Which control's tip shows, one at a time (navigation.md, "Tooltips"; rekta.js tips(), :3295–3407). A tip shows after
// the pointer has rested on its control for tip-delay, at once when focus arrives by keyboard or when moving on from
// another tip; controls report only a mouse or pen, and a tap of a finger on a disabled app-bar control shows its
// reason at once and leaves it standing. Escape (key layer 45), a press, scrolling or leaving hide it; a host lays
// PressHidesTips over its window and reports scrolling with hide(). A Tooltip draws it.
QtObject {
    id: tips

    // The control whose tip shows, and its words.
    property Item target: null
    property string text
    // The control the pointer rests on while tip-delay runs.
    property Item waiting: null
    property string waitingText
    // When a tip last hid: a pointer that moves on within tip-delay shows the next one at once.
    property double hiddenAt: -Infinity
    // Set by a tap: the tip stays when its control reports leaving, until a press or hide() (rekta.js:3380, :3388).
    // An item reference, so it clears itself when the control is destroyed.
    property Item tappedControl: null

    // The control a host put the focus on itself, as a panel does on opening: its tip waits until the person goes there.
    property Item held: null

    readonly property Timer delay: Timer {
        interval: Tokens.durationTipDelay
        onTriggered: tips.show(tips.waiting, tips.waitingText)
    }

    // The pointer (a mouse or pen) came onto a control.
    function rest(control: Item, words: string) {
        release(control);
        if (control === target)
            return;
        if (target || Date.now() - hiddenAt < Tokens.durationTipDelay) {
            show(control, words);
            return;
        }
        waiting = control;
        waitingText = words;
        delay.restart();
    }

    // At once: focus arrived by keyboard, or the pointer moved on from another tip.
    function show(control: Item, words: string) {
        if (isHeld(control))
            return;
        delay.stop();
        tappedControl = null;
        waiting = null;
        text = words;
        target = control;
    }

    // A finger tapped the control: its tip stands, whatever hover a finger leaves behind.
    function showTapped(control: Item, words: string) {
        show(control, words);
        tappedControl = control;
    }

    // The pointer or the focus left a control.
    function leave(control: Item) {
        release(control);
        if (tappedControl)
            return;
        if (control === target || control === waiting)
            hide();
    }

    // Holds back the tip of the focusable `control` until the focus or the pointer leaves or comes to it.
    function holdBack(control: Item) {
        held = control;
        if (isHeld(target))
            hide();
    }

    function release(control: Item) {
        if (isHeld(control))
            held = null;
    }

    function isHeld(control: Item): bool {
        for (let item = control; item && held; item = item.parent) {
            if (item === held)
                return true;
            // Another control inside the held one, such as a row's button, has its own tip.
            if (item.activeFocusOnTab)
                return false;
        }
        return false;
    }

    function hide() {
        delay.stop();
        tappedControl = null;
        waiting = null;
        if (!target)
            return;
        target = null;
        hiddenAt = Date.now();
    }

    Component.onCompleted: KeyLayers.on(45, event => {
        if (event.key !== Qt.Key_Escape || !tips.target)
            return false;
        tips.hide();
        return true;
    })
}
