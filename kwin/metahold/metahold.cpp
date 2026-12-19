#include "effect/effect.h"
#include "input.h"
#include "input_event.h"
#include "input_event_spy.h"
#include "keyboard_input.h"
#include "wayland/seat.h"
#include "wayland_server.h"
#include "window.h"

#include <QDBusConnection>
#include <QTimer>

#include <algorithm>
#include <chrono>
#include <utility>
#include <vector>

namespace KWin
{

static bool isMeta(Qt::Key key)
{
    return key == Qt::Key_Meta || key == Qt::Key_Super_L || key == Qt::Key_Super_R;
}

// Keys typed as Meta alone comes up would reach the window behind: the shell's Start asks for the keyboard only once the
// shortcut has travelled to it, some milliseconds later. From that Meta on, this holds every key event back until KWin
// gives the keyboard to a surface, and then hands them on in order, as KWin's own forwarding filter does. The shell
// frees them sooner when it opens no Start for that Meta; after the limit they go where they would have gone.
// ponytail: modifiers reach the Start as they stand when it takes the keyboard, so a Shift pressed and released within
// the hold types its letter small; KWin sends modifier state only with the keyboard's enter and its changes.
class KeyHold : public QObject, public InputEventFilter
{
public:
    KeyHold()
        : InputEventFilter(InputFilterOrder::Effects)
    {
        input()->installInputEventFilter(this);
        connect(waylandServer()->seat(), &SeatInterface::focusedKeyboardSurfaceAboutToChange, this, [this](SurfaceInterface *next) {
            if (m_holding && next) {
                QMetaObject::invokeMethod(this, &KeyHold::handOn, Qt::QueuedConnection);
            }
        });
        m_limit.setSingleShot(true);
        m_limit.setInterval(std::chrono::milliseconds(150));
        connect(&m_limit, &QTimer::timeout, this, &KeyHold::flush);
    }

    // A surface of the shell that has the keyboard already needs no hold: Meta toggles the Start that has it.
    void begin()
    {
        if (m_holding || shellHasKeyboard()) {
            return;
        }
        m_holding = true;
        m_limit.start();
    }

    void release()
    {
        if (m_holding) {
            flush();
        }
    }

    bool keyboardKey(KeyboardKeyEvent *event) override
    {
        if (!m_holding || isMeta(event->key)) {
            return false;
        }
        if (event->state == KeyboardKeyState::Pressed) {
            input()->keyboard()->addFilteredKey(event->nativeScanCode);
        } else if (!wasKept(event->nativeScanCode)) {
            return false;
        }
        m_kept.push_back(*event);
        return true;
    }

private:
    void flush()
    {
        m_holding = false;
        m_limit.stop();
        SeatInterface *seat = waylandServer()->seat();
        input()->keyboard()->update();
        for (const KeyboardKeyEvent &event : std::exchange(m_kept, {})) {
            seat->setTimestamp(event.timestamp);
            seat->notifyKeyboardKey(event.nativeScanCode, event.state, event.serial);
        }
    }

    bool shellHasKeyboard() const
    {
        SurfaceInterface *focus = waylandServer()->seat()->focusedKeyboardSurface();
        Window *window = focus ? waylandServer()->findWindow(focus) : nullptr;
        return window && window->inherits("KWin::LayerShellV1Window");
    }

    bool wasKept(quint32 key) const
    {
        return std::ranges::any_of(m_kept, [key](const KeyboardKeyEvent &kept) {
            return kept.nativeScanCode == key;
        });
    }

    // Queued so the surface has the keyboard when the keys arrive; the change itself is only about to happen.
    void handOn()
    {
        if (waylandServer()->seat()->focusedKeyboardSurface()) {
            release();
        }
    }

    bool m_holding = false;
    QTimer m_limit;
    std::vector<KeyboardKeyEvent> m_kept;
};

// Tells the shell over D-Bus when Meta goes down with no other modifier, and when that ends: Meta comes up, or another
// key, a pointer button or the wheel comes first. That is KWin's own rule for a shortcut of modifiers alone, so the
// shell's Meta shortcut fires on release exactly when ended() follows alone() through Meta's release. It draws nothing,
// and holds the keys typed after that release until the Start has the keyboard.
class MetaHoldEffect : public Effect, public InputEventSpy
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.rekta.MetaHold")

public:
    MetaHoldEffect()
    {
        QDBusConnection::sessionBus().registerObject(QStringLiteral("/RektaMetaHold"), this,
                                                     QDBusConnection::ExportScriptableSignals | QDBusConnection::ExportScriptableSlots);
        input()->installInputEventSpy(this);
    }

    bool isActive() const override
    {
        return false;
    }

    void keyboardKey(KeyboardKeyEvent *event) override
    {
        if (event->state == KeyboardKeyState::Repeated) {
            return;
        }
        const bool metaDown = isMeta(event->key) && event->state == KeyboardKeyState::Pressed;
        if (metaDown && (event->modifiersRelevantForGlobalShortcuts & ~Qt::MetaModifier) == Qt::NoModifier) {
            m_alone = true;
            Q_EMIT alone();
            return;
        }
        if (m_alone && isMeta(event->key) && event->state == KeyboardKeyState::Released) {
            m_keys.begin();
        }
        end();
    }

    void pointerButton(PointerButtonEvent *) override
    {
        end();
    }

    void pointerAxis(PointerAxisEvent *) override
    {
        end();
    }

public Q_SLOTS:
    // The shell opens no Start for this Meta; the keys held for it go where they would have gone.
    Q_SCRIPTABLE void releaseKeys()
    {
        m_keys.release();
    }

Q_SIGNALS:
    Q_SCRIPTABLE void alone();
    Q_SCRIPTABLE void ended();

private:
    void end()
    {
        if (!m_alone) {
            return;
        }
        m_alone = false;
        Q_EMIT ended();
    }

    bool m_alone = false;
    KeyHold m_keys;
};

KWIN_EFFECT_FACTORY(MetaHoldEffect, "metadata.json")

} // namespace KWin

#include "metahold.moc"
