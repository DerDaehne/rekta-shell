#pragma once

#include "blurbehind.h"
#include "core/region.h"
#include "scene/backgroundeffectitem.h"
#include "scene/item.h"

#include <QObject>
#include <QPointer>
#include <QString>

#include <chrono>
#include <functional>
#include <memory>
#include <optional>
#include <unordered_map>

namespace KWin
{

class EffectWindow;
class LogicalOutput;
class RenderTarget;
class RenderViewport;
class WindowPaintData;
class WindowPrePaintData;

// How much of a window shows, on its way from `from` to `to` since it set off. While it is held, KWin gives the window
// no plane of its own, where it would show opaque, nor scans it out.
struct Shade {
    ItemEffect held;
    // While the window is blurred behind: KWin repaints all of its frame with whatever changes behind or in it.
    std::unique_ptr<BackgroundEffectItem> behind;
    // Where its frame shows what lies behind it: nowhere while it is opaque, nor under opaque windows over it, nor
    // under see-through ones blurred behind, whose blur takes it in.
    Region shows;
    qreal from = 1;
    qreal to = 1;
    // How far apart the ends of its change lie, kept as it turns round on the way.
    qreal whole = 1;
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
// that closes keeps what it shows while KWin takes it away. What lies behind a see-through window is blurred, as behind
// the shell's glass.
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
    // The windows are painted from the bottom up after this, on one screen. While `windowsYield`, to the Start or
    // another surface over them all, they are not drawn where they lie: `steppedAbout` names the screen whose centre a
    // window steps back about, or none, and a window hides only those that step back about the same.
    void beginScreen(bool windowsYield, const std::function<LogicalOutput *(EffectWindow *)> &steppedAbout);
    void prePaint(EffectWindow *w, WindowPrePaintData &data);
    void paint(EffectWindow *w, WindowPaintData &data) const;
    // `deviceRegion` grown by all of each blurred window it reaches where that shows on `screen`, whose frame is drawn
    // where `transform` takes it this frame.
    Region withWholeBlurs(LogicalOutput *screen, const RenderViewport &viewport, const Region &deviceRegion,
                          const std::function<void(EffectWindow *, WindowPaintData &)> &transform);
    // What lies behind the window, blurred where it is drawn by `data`.
    void blurBehind(const RenderTarget &target, const RenderViewport &viewport, EffectWindow *w,
                    const WindowPaintData &data, const Region &deviceRegion);
    // rekta-reflow has the window on its way, and draws it where GlidingBoxRole says.
    static bool glides(const EffectWindow *w);
    void forget(LogicalOutput *screen);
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
    void forgetBlurLater();

    QPointer<QObject> m_rules;
    BlurBehind m_blur;
    QString m_mode = QStringLiteral("none");
    qreal m_step = 1;
    QPointer<EffectWindow> m_active;
    std::unordered_map<EffectWindow *, Shade> m_shades;
    // Where blurred windows lie under the window painted now, in the logical space.
    Region m_blurredBelow;
    bool m_windowsYield = false;
    // The turnstile was last told of some window.
    bool m_shownAny = false;
};

} // namespace KWin
