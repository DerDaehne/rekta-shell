#include "effect/effect.h"
#include "input.h"
#include "input_event.h"
#include "input_event_spy.h"
#include "keyboard_input.h"
#include "wayland/layershell_v1.h"
#include "wayland/seat.h"
#include "wayland/surface.h"
#include "wayland_server.h"
#include "xkb.h"

#include <QDBusConnection>
#include <QPointer>
#include <QTimer>

#include <algorithm>
#include <chrono>
#include <utility>
#include <vector>

namespace KWin
{

// The Start's layer namespace, by which rekta-fadeback knows it too.
static constexpr QLatin1StringView StartScope("dOck");
// Meta's release to the Start's keyboard takes about ten milliseconds; the limit only bounds a shell that has stalled.
static constexpr std::chrono::milliseconds HoldLimit(150);
// A Qt window takes keys sent as it receives the keyboard only a few milliseconds later: with the side panel having
// had the keyboard, the Start lost the first key at 3 ms and kept it at 6.
static constexpr std::chrono::milliseconds SettleTime(15);

static bool isMeta(Qt::Key key)
{
    return key == Qt::Key_Meta || key == Qt::Key_Super_L || key == Qt::Key_Super_R;
}

// A key event as KWin made it, and the modifiers its processing left, which KWin sends to the seat after the key.
struct HeldKey
{
    KeyboardKeyEvent event;
    quint32 depressed;
    quint32 latched;
    quint32 locked;
    quint32 layout;
};

// Keys typed as Meta alone comes up would reach the window behind: the shell's Start asks for the keyboard only once the
// shortcut has travelled to it. From that Meta on, until the Start has the keyboard, this holds every key event back and
// then hands them on in order, as KWin's own forwarding filter does. Where the keyboard goes to anything else, the keys
// go where they would have gone, at once: a window drops keys that arrive in the batch of its activation. The shell frees
// them sooner when it opens no Start for that Meta.
class KeyHold : public QObject, public InputEventFilter
{
public:
    KeyHold()
        : InputEventFilter(InputFilterOrder::Effects)
    {
        input()->installInputEventFilter(this);
        connect(waylandServer()->findChild<LayerShellV1Interface *>(), &LayerShellV1Interface::surfaceCreated, this, [this](LayerSurfaceV1Interface *layer) {
            if (layer->scope() == StartScope) {
                m_start = layer->surface();
            }
        });
        connect(waylandServer()->seat(), &SeatInterface::focusedKeyboardSurfaceAboutToChange, this, [this](SurfaceInterface *next) {
            if (m_holding) {
                handOver(next);
            }
        });
        m_limit.setSingleShot(true);
        m_limit.setInterval(HoldLimit);
        connect(&m_limit, &QTimer::timeout, this, [this] {
            flush(Focus::Pick);
        });
    }

    // A Start that has the keyboard already needs no hold: Meta closes it.
    void begin()
    {
        if (m_holding || isStart(waylandServer()->seat()->focusedKeyboardSurface())) {
            return;
        }
        m_holding = true;
        m_limit.start();
    }

    void release()
    {
        if (m_holding) {
            flush(Focus::Pick);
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
        const auto &modifiers = input()->keyboard()->xkb()->modifierState();
        m_kept.push_back({*event, modifiers.depressed, modifiers.latched, modifiers.locked, input()->keyboard()->xkb()->currentLayout()});
        return true;
    }

private:
    enum class Focus {
        Pick,
        Keep,
    };

    // The seat tells before it changes: the Start gets the keys once it has the keyboard. From a window the keyboard
    // goes elsewhere, and the keys go to that window now. A surface of the shell that gives way, as the side panel does
    // for the Start, or no surface, only steps on the way to the Start: the limit ends the wait if it does not come.
    void handOver(SurfaceInterface *next)
    {
        SurfaceInterface *old = waylandServer()->seat()->focusedKeyboardSurface();
        if (isStart(next)) {
            QTimer::singleShot(SettleTime, this, &KeyHold::handOn);
        } else if (next && old && old->role() != LayerSurfaceV1Interface::role()) {
            flush(Focus::Keep);
        }
    }

    void handOn()
    {
        if (waylandServer()->seat()->focusedKeyboardSurface()) {
            release();
        }
    }

    // Keep: to the surface that has the keyboard, whatever is changing it; picking would enter the change again.
    void flush(Focus focus)
    {
        m_holding = false;
        m_limit.stop();
        SeatInterface *seat = waylandServer()->seat();
        if (focus == Focus::Pick) {
            input()->keyboard()->update();
        }
        for (const HeldKey &held : std::exchange(m_kept, {})) {
            seat->setTimestamp(held.event.timestamp);
            seat->notifyKeyboardKey(held.event.nativeScanCode, held.event.state, held.event.serial);
            seat->notifyKeyboardModifiers(held.depressed, held.latched, held.locked, held.layout);
        }
        input()->keyboard()->xkb()->forwardModifiers();
    }

    bool isStart(SurfaceInterface *surface) const
    {
        return surface && surface == m_start;
    }

    bool wasKept(quint32 key) const
    {
        return std::ranges::any_of(m_kept, [key](const HeldKey &held) {
            return held.event.nativeScanCode == key;
        });
    }

    QPointer<SurfaceInterface> m_start;
    bool m_holding = false;
    QTimer m_limit;
    std::vector<HeldKey> m_kept;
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
