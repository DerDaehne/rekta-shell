#include "seethrough.h"

#include "core/region.h"
#include "core/renderviewport.h"
#include "effect/effect.h"
#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "scene/borderradius.h"
#include "scene/windowitem.h"
#include "window.h"

#include <QVariantMap>

#include <algorithm>
#include <vector>

using namespace std::chrono_literals;

namespace KWin
{

// A window, its dialogs and its popups are one group, known by the window they all belong to.
static EffectWindow *mainOf(EffectWindow *w)
{
    while (EffectWindow *parent = w->transientFor()) {
        w = parent;
    }
    return w;
}

// Other programs' windows with their dialogs and popups: never a surface of the shell or of KWin, nor the lock screen,
// the input method, the splash or the desktop. ponytail: an unmanaged X11 window belongs to no group and stays opaque.
static bool seenThrough(EffectWindow *w)
{
    EffectWindow *main = mainOf(w);
    const bool program = main->isManaged() && (main->isNormalWindow() || main->isDialog() || main->isUtility());
    const bool layer = main->window()->inherits("KWin::LayerShellV1Window");
    return program && !layer && !main->window()->isInternal() && !w->isLockScreen() && !w->isInputMethod();
}

// Where the window's frame is drawn: KWin scales a window about its position and shifts it by the paint data.
static RectF drawnFrame(const EffectWindow *w, const WindowPaintData &data)
{
    const RectF frame = w->frameGeometry();
    const QPointF shift(data.xTranslation(), data.yTranslation());
    const QPointF corner = w->pos() + shift + QPointF((frame.x() - w->pos().x()) * data.xScale(), (frame.y() - w->pos().y()) * data.yScale());
    return RectF(corner, QSizeF(frame.width() * data.xScale(), frame.height() * data.yScale()));
}

SeeThrough::SeeThrough(QObject *rules)
    : m_rules(rules)
    , m_blur(rules ? rules->property("blurPasses").toInt() : 0, rules ? rules->property("blurOffset").toReal() : 0)
{
    if (!m_rules) {
        return;
    }
    connect(effects, &EffectsHandler::windowAdded, this, [this](EffectWindow *w) {
        watch(w);
        stand(w, target(w));
        publish();
    });
    connect(effects, &EffectsHandler::windowActivated, this, &SeeThrough::follow);
    connect(effects, &EffectsHandler::windowClosed, this, &SeeThrough::close);
    connect(effects, &EffectsHandler::windowDeleted, this, [this](EffectWindow *w) {
        m_shades.erase(w);
        publish();
    });
    for (EffectWindow *w : effects->stackingOrder()) {
        watch(w);
    }
    follow(effects->activeWindow());
}

// The turnstile outlives the effect in KWin's engine.
SeeThrough::~SeeThrough()
{
    if (m_rules) {
        m_rules->setProperty("shown", QVariantMap());
    }
}

void SeeThrough::set(const QString &mode, qreal opacity)
{
    const bool known = mode == QLatin1StringView("none") || mode == QLatin1StringView("inactive") || mode == QLatin1StringView("all");
    if (!m_rules || !known || !(opacity > 0 && opacity <= 1)) {
        return;
    }
    m_mode = mode;
    m_step = opacity;
    retarget();
}

// The active window and its group (shell.md:213–220): another program's window takes it as it takes the keyboard.
// While a surface of the shell holds the keyboard, or none does, the window that had it last stays the active one
// (shell.md:218–220); it turns inactive once another program's window takes the keyboard, or as it goes.
void SeeThrough::follow(EffectWindow *activated)
{
    if (!activated || !seenThrough(activated)) {
        return;
    }
    m_active = activated;
    retarget();
}

// KWin has marked the window deleted by now, so no change of target reaches it: it keeps what it shows as it goes.
void SeeThrough::close(EffectWindow *w)
{
    if (w == m_active) {
        m_active = nullptr;
        retarget();
    }
    if (auto it = m_shades.find(w); it != m_shades.end()) {
        it->second.to = it->second.opacity;
    }
    settle();
}

// ponytail: a transient-parent change after mapping applies only at the next occasion; upgrade path is Window::transientChanged.
void SeeThrough::watch(EffectWindow *w)
{
    for (auto changed : {&EffectWindow::windowFullScreenChanged, &EffectWindow::windowKeepAboveChanged}) {
        connect(w, changed, this, [this, w] {
            head(w, target(w));
            settle();
        });
    }
}

qreal SeeThrough::target(EffectWindow *w) const
{
    if (m_mode == QLatin1StringView("none") || !seenThrough(w)) {
        return 1;
    }
    const bool active = m_active && mainOf(w) == mainOf(m_active);
    const bool dialog = w->transientFor();
    const bool keptAbove = w->keepAbove() || w->window()->isPictureInPicture();
    double opacity = 1;
    QMetaObject::invokeMethod(m_rules, "opacity", qReturnArg(opacity), m_mode, double(m_step), active, dialog,
                              w->isFullScreen(), keptAbove);
    return opacity;
}

// Nothing to ask while no window shows anything behind it and none is meant to.
void SeeThrough::retarget()
{
    if (m_mode == QLatin1StringView("none") && m_shades.empty()) {
        return;
    }
    for (EffectWindow *w : effects->stackingOrder()) {
        if (!w->isDeleted()) {
            head(w, target(w));
        }
    }
    settle();
}

// A state change from what the window shows now; under reduced motion it stands there at once.
void SeeThrough::head(EffectWindow *w, qreal to)
{
    if (!m_shades.contains(w) && to == 1) {
        return;
    }
    auto [it, comes] = m_shades.try_emplace(w);
    Shade &shade = it->second;
    if (comes) {
        shade.held = ItemEffect(w->windowItem());
    }
    if (shade.to == to) {
        return;
    }
    shade.from = shade.opacity;
    shade.to = to;
    shade.setOffAt.reset();
    shade.elapsed = 0ns;
    if (effects->animationTimeFactor() == 0) {
        shade.opacity = to;
    }
    w->addRepaintFull();
}

// A window that comes shows at once what it shows at rest.
void SeeThrough::stand(EffectWindow *w, qreal opacity)
{
    m_shades.erase(w);
    if (opacity == 1) {
        return;
    }
    Shade &shade = m_shades[w];
    shade.held = ItemEffect(w->windowItem());
    shade.from = shade.to = shade.opacity = opacity;
}

// Timed by the presentation of the frame the window set off in, on whichever screen shows it first.
void SeeThrough::advance(std::chrono::nanoseconds presentation)
{
    bool moved = false;
    for (auto &[w, shade] : m_shades) {
        if (!shade.moving()) {
            continue;
        }
        if (!shade.setOffAt) {
            shade.setOffAt = presentation;
        }
        shade.elapsed = std::max(shade.elapsed, presentation - *shade.setOffAt);
        const double elapsed = std::chrono::duration<double, std::milli>(shade.elapsed).count();
        double opacity = shade.to;
        if (effects->animationTimeFactor() != 0) {
            QMetaObject::invokeMethod(m_rules, "along", qReturnArg(opacity), double(shade.from), double(shade.to), elapsed);
        }
        shade.opacity = opacity;
        moved = true;
    }
    if (moved) {
        restOpaque();
        publish();
    }
}

void SeeThrough::repaintMoving() const
{
    for (const auto &[w, shade] : m_shades) {
        if (shade.moving()) {
            w->addRepaintFull();
        }
    }
}

// What every change of target ends in: what stands opaque at rest is dropped, and the turnstile is told.
void SeeThrough::settle()
{
    restOpaque();
    publish();
}

// An opaque window at rest is drawn as KWin draws it, and may have a plane of its own again.
void SeeThrough::restOpaque()
{
    std::erase_if(m_shades, [](const auto &entry) {
        return !entry.second.moving() && entry.second.opacity == 1;
    });
}

// The turnstile draws the windows itself, so it takes how much of each shows from the rules.
void SeeThrough::publish()
{
    if (m_shades.empty() && !m_shownAny) {
        return;
    }
    QVariantMap shown;
    for (const auto &[w, shade] : m_shades) {
        shown.insert(w->internalId().toString(), shade.opacity);
    }
    m_rules->setProperty("shown", shown);
    m_shownAny = !m_shades.empty();
    if (!m_shownAny) {
        forgetBlurLater();
    }
}

// Once all is opaque, the blur's scratch textures go; out of the frame being painted, whose screen may be another
// GPU's.
void SeeThrough::forgetBlurLater()
{
    QMetaObject::invokeMethod(this, [this] {
        if (m_shades.empty()) {
            m_blur.forgetAll();
        }
    }, Qt::QueuedConnection);
}

void SeeThrough::beginScreen()
{
    m_blurredBelow = Region();
}

// A window over a blurred one never hides from KWin what lies under it: the blur reads it, also near the edges of what
// it covers.
void SeeThrough::prePaint(EffectWindow *w, WindowPrePaintData &data)
{
    const Rect frame = w->frameGeometry().toAlignedRect();
    if (m_blurredBelow.intersects(frame)) {
        data.setTranslucent();
    }
    if (auto it = m_shades.find(w); it != m_shades.end() && it->second.opacity < 1) {
        data.setTranslucent();
        m_blurredBelow |= frame;
    }
}

void SeeThrough::paint(EffectWindow *w, WindowPaintData &data) const
{
    if (auto it = m_shades.find(w); it != m_shades.end()) {
        data.multiplyOpacity(it->second.opacity);
    }
}

// The scratch textures keep nothing of an earlier frame, so a blur is drawn from all that lies behind its window or not
// at all: whatever repaints a part of a blurred window, from behind, over or in it, repaints all of it. That may in
// turn reach another.
Region SeeThrough::withWholeBlurs(LogicalOutput *screen, const RenderViewport &viewport, const Region &deviceRegion,
                                  const std::function<void(EffectWindow *, WindowPaintData &)> &transform)
{
    m_blur.paintOn(screen);
    std::vector<Rect> wholes;
    for (const auto &[w, shade] : m_shades) {
        if (shade.opacity < 1 && w->isVisible()) {
            WindowPaintData data;
            transform(w, data);
            wholes.push_back(viewport.mapToDeviceCoordinatesAligned(drawnFrame(w, data)) & viewport.deviceRect());
        }
    }
    Region region = deviceRegion;
    const auto reached = [&region](const Rect &whole) {
        return region.intersects(whole);
    };
    for (auto it = std::ranges::find_if(wholes, reached); it != wholes.end(); it = std::ranges::find_if(wholes, reached)) {
        region |= *it;
        wholes.erase(it);
    }
    return region;
}

// Its corners as round as it shows them. As much of the blur shows as other effects leave of the window, so one that
// fades the window out takes its blur along.
void SeeThrough::blurBehind(const RenderTarget &target, const RenderViewport &viewport, EffectWindow *w,
                            const WindowPaintData &data, const Region &deviceRegion)
{
    const auto it = m_shades.find(w);
    if (it == m_shades.end() || !(it->second.opacity < 1)) {
        return;
    }
    const BorderRadius radius = w->window()->borderRadius().scaled(data.xScale());
    m_blur.draw(target, viewport, drawnFrame(w, data), radius, deviceRegion, data.opacity() / it->second.opacity);
}

void SeeThrough::forget(LogicalOutput *screen)
{
    m_blur.forget(screen);
}

bool SeeThrough::active() const
{
    return !m_shades.empty();
}

} // namespace KWin
