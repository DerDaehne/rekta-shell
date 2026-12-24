#include "seethrough.h"

#include "glidingbox.h"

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
#include <cmath>
#include <limits>
#include <ranges>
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

// Where the window's frame shows before the windows step back: on its way while rekta-reflow glides it.
static RectF shownFrame(const EffectWindow *w)
{
    const RectF box = w->data(GlidingBoxRole).toRectF();
    return box.isEmpty() ? w->frameGeometry() : box;
}

// Where the window's frame is drawn: KWin scales a window about its position and shifts it by the paint data, which holds
// the way of a gliding window too.
static RectF drawnFrame(const EffectWindow *w, const WindowPaintData &data)
{
    const RectF frame(w->frameGeometry().topLeft(), shownFrame(w).size());
    const QPointF inset = frame.topLeft() - w->pos();
    const QPointF shift(data.xTranslation() + inset.x() * data.xScale(), data.yTranslation() + inset.y() * data.yScale());
    return RectF(w->pos() + shift, QSizeF(frame.width() * data.xScale(), frame.height() * data.yScale()));
}

static Region insideCorners(EffectWindow *w, const RegionF &region)
{
    return w->window()->borderRadius().clip(region, w->frameGeometry()).roundedIn();
}

// Where the window lets nothing behind it show, in the screens' space: what its surfaces and its decoration call opaque,
// less its rounded corners.
static Region opaqueOf(EffectWindow *w)
{
    RegionF opaque;
    QList<Item *> items{w->windowItem()};
    while (!items.isEmpty()) {
        Item *item = items.takeLast();
        if (item->isVisible()) {
            opaque |= item->mapToScene(item->opaque() & item->rect());
            items.append(item->childItems());
        }
    }
    return insideCorners(w, opaque);
}

// ponytail: a window that another effect than rekta-reflow fades or moves still hides what it covers at rest, and a
// see-through window under it shows unblurred for as long. Should such an effect be turned on, ask its paint data instead.
static bool hides(EffectWindow *w)
{
    return !w->isDeleted() && w->isVisible() && w->opacity() == 1 && !w->data(GlidingBoxRole).isValid();
}

// A window blurred behind shows where nothing in `hidden` covers its frame. While it shows anywhere, KWin repaints all
// of its frame with whatever changes behind or in it: the item lies over the window's own surfaces to count theirs too.
// A gliding window shows all of its box, which rekta-reflow has repainted in every frame.
static void show(EffectWindow *w, Shade &shade, const Region &hidden)
{
    const bool blurred = shade.opacity < 1 && w->isVisible();
    const bool glides = SeeThrough::glides(w);
    shade.shows = blurred ? Region(shownFrame(w).toAlignedRect()) - (glides ? Region() : hidden) : Region();
    if (shade.shows.isEmpty() || glides) {
        shade.behind.reset();
        return;
    }
    if (!shade.behind) {
        shade.behind = std::make_unique<BackgroundEffectItem>(w->windowItem());
        shade.behind->setZ(std::numeric_limits<int>::max());
    }
    shade.behind->setEffectBoundingRect(RectF(QPointF(), w->frameGeometry().size()));
}

// What a window keeps from view of the see-through windows under it: an opaque window its opaque parts, and one blurred
// behind its whole frame, since its blur takes in all that lies below, see-through windows with what shows through them.
static Region coverOf(EffectWindow *w, const Shade *shade)
{
    if (!hides(w)) {
        return Region();
    }
    if (!shade) {
        return opaqueOf(w);
    }
    return shade->shows.isEmpty() ? Region() : insideCorners(w, RegionF(w->frameGeometry()));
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

// The active window and its group (shell.md:217–224): another program's window takes it as it takes the keyboard.
// While a surface of the shell holds the keyboard, or none does, the window that had it last stays the active one
// (shell.md:222–224); it turns inactive once another program's window takes the keyboard, or as it goes.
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
    if (!shade.moving()) {
        shade.whole = std::abs(to - shade.opacity);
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
            QMetaObject::invokeMethod(m_rules, "along", qReturnArg(opacity), double(shade.from), double(shade.to), elapsed,
                                      double(shade.whole));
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

// From the top down: a see-through window shows where no window over it hides its frame, and only there is anything
// behind it to blur. A window wholly hidden costs nothing, also one wholly under a see-through window that is blurred.
// Windows stepping back about one screen's centre shrink alike, so there one hides another as it does at rest.
void SeeThrough::beginScreen(bool windowsYield, const std::function<LogicalOutput *(EffectWindow *)> &steppedAbout)
{
    m_windowsYield = windowsYield;
    m_blurredBelow = Region();
    std::unordered_map<LogicalOutput *, Region> hidden;
    const QList<EffectWindow *> stacked = effects->stackingOrder();
    for (EffectWindow *w : stacked | std::views::reverse) {
        const auto it = m_shades.find(w);
        Shade *shade = it == m_shades.end() ? nullptr : &it->second;
        Region &hiddenAlike = hidden[steppedAbout(w)];
        if (shade) {
            show(w, *shade, hiddenAlike);
        }
        hiddenAlike |= coverOf(w, shade);
    }
}

// A see-through window hides nothing from KWin, and neither does a window over one that shows: the blur reads what
// lies under it, also near the edges of what it covers.
void SeeThrough::prePaint(EffectWindow *w, WindowPrePaintData &data)
{
    const Rect frame = shownFrame(w).toAlignedRect();
    if (m_blurredBelow.intersects(frame)) {
        data.setTranslucent();
    }
    const auto it = m_shades.find(w);
    if (it == m_shades.end() || !(it->second.opacity < 1)) {
        return;
    }
    data.setTranslucent();
    if (!it->second.shows.isEmpty()) {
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
// at all: whatever repaints a part of a blurred window where it shows, from behind, over or in it, repaints all of it.
// That may in turn reach another. KWin has done so already for what changed behind or in the window; what is left is
// what changed over it, where the rest of the frame is drawn again as it was. KWin does not know where a gliding window's
// box is, and rekta-reflow draws nothing while that waits for its program: what changes behind it repaints all of it in
// the next frame too, for the buffers that hold it as it was.
Region SeeThrough::withWholeBlurs(LogicalOutput *screen, const RenderViewport &viewport, const Region &deviceRegion,
                                  const std::function<void(EffectWindow *, WindowPaintData &)> &transform)
{
    m_blur.paintOn(screen);
    struct Blurred {
        Region shows;
        Rect whole;
        bool glides;
    };
    std::vector<Blurred> blurred;
    for (const auto &[w, shade] : m_shades) {
        if (shade.shows.isEmpty()) {
            continue;
        }
        WindowPaintData data;
        transform(w, data);
        const QPointF way = shownFrame(w).topLeft() - w->frameGeometry().topLeft();
        data += QPointF(way.x() * data.xScale(), way.y() * data.yScale());
        const Rect whole = viewport.mapToDeviceCoordinatesAligned(drawnFrame(w, data)) & viewport.deviceRect();
        blurred.push_back({m_windowsYield ? Region(whole) : viewport.mapToDeviceCoordinatesAligned(shade.shows), whole, glides(w)});
    }
    Region region = deviceRegion;
    const auto reached = [&region](const Blurred &window) {
        return region.intersects(window.shows);
    };
    for (auto touched = std::ranges::find_if(blurred, reached); touched != blurred.end();
         touched = std::ranges::find_if(blurred, reached)) {
        if (touched->glides && !deviceRegion.contains(touched->whole)) {
            effects->addRepaint(viewport.mapFromDeviceCoordinatesAligned(touched->whole));
        }
        region |= touched->whole;
        blurred.erase(touched);
    }
    return region;
}

// Only where the window shows, with its corners as round as it shows them. As much of the blur shows as other effects
// leave of the window, so one that fades the window out takes its blur along.
void SeeThrough::blurBehind(const RenderTarget &target, const RenderViewport &viewport, EffectWindow *w,
                            const WindowPaintData &data, const Region &deviceRegion)
{
    const QVariant glidingBox = w->data(GlidingBoxRole);
    const bool onlyPictured = glidingBox.isValid() && glidingBox.toRectF().isEmpty();
    const auto it = m_shades.find(w);
    if (it == m_shades.end() || onlyPictured) {
        return;
    }
    const Shade &shade = it->second;
    const bool repainted = m_windowsYield || glides(w) || deviceRegion.intersects(viewport.mapToDeviceCoordinatesAligned(shade.shows));
    if (shade.shows.isEmpty() || !repainted) {
        return;
    }
    const BorderRadius radius = w->window()->borderRadius().scaled(data.xScale());
    m_blur.draw(target, viewport, drawnFrame(w, data), radius, deviceRegion, data.opacity() / shade.opacity);
}

bool SeeThrough::glides(const EffectWindow *w)
{
    return !w->data(GlidingBoxRole).toRectF().isEmpty();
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
