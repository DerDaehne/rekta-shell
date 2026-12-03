#pragma once

#include "scene/item.h"

#include <QObject>
#include <QPointer>
#include <QString>

#include <chrono>
#include <optional>
#include <unordered_map>

namespace KWin
{

class EffectWindow;
class WindowPaintData;
class WindowPrePaintData;

// How much of a window shows, on its way from `from` to `to` since it set off. While it is held, KWin gives the window
// no plane of its own, where it would show opaque, nor scans it out.
struct Shade {
    ItemEffect held;
    qreal from = 1;
    qreal to = 1;
    qreal opacity = 1;
    std::optional<std::chrono::nanoseconds> setOffAt;
    std::chrono::nanoseconds elapsed{0};

    bool moving() const
    {
        return opacity != to;
    }
};

// Other programs' windows seen through as the shell says, by the shell's rules in the Rekta module: how much of each
// shows is set as it is drawn, never as the window's own opacity, which a screencast of the window and KWin's window
// rules follow. A window turns between see-through and opaque as a state change; a new one comes as it stays, and one
// that closes keeps what it shows while KWin takes it away.
class SeeThrough : public QObject
{
    Q_OBJECT

public:
    explicit SeeThrough(QObject *rules);
    ~SeeThrough() override;

    // `mode` is none, inactive or all, `opacity` in (0, 1]; anything else changes nothing.
    void set(const QString &mode, qreal opacity);
    void advance(std::chrono::nanoseconds presentation);
    void repaintMoving() const;
    void prePaint(EffectWindow *w, WindowPrePaintData &data) const;
    void paint(EffectWindow *w, WindowPaintData &data) const;
    // Some window shows what lies behind it, or is on its way.
    bool active() const;

private:
    void follow(EffectWindow *activated);
    void close(EffectWindow *w);
    void watch(EffectWindow *w);
    qreal target(EffectWindow *w) const;
    void retarget();
    void head(EffectWindow *w, qreal to);
    void stand(EffectWindow *w, qreal opacity);
    void settle();
    void restOpaque();
    void publish();

    QPointer<QObject> m_rules;
    QString m_mode = QStringLiteral("none");
    qreal m_step = 1;
    QPointer<EffectWindow> m_active;
    std::unordered_map<EffectWindow *, Shade> m_shades;
    // The turnstile was last told of some window.
    bool m_shownAny = false;
};

} // namespace KWin
