// SPDX-License-Identifier: MIT
#include "boxpainter.h"
#include "glide.h"
#include "glidingbox.h"

#include "core/backendoutput.h"
#include "core/output.h"
#include "core/pixelgrid.h"
#include "core/region.h"
#include "core/renderloop.h"
#include "core/renderviewport.h"
#include "effect/effect.h"
#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "scene/windowitem.h"
#include "wayland/surface.h"
#include "window.h"

#include <QLoggingCategory>
#include <QMatrix4x4>
#include <QPointer>
#include <QQmlEngine>
#include <QTimer>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <unordered_map>
#include <vector>

// Silent unless asked for: QT_LOGGING_RULES="rekta.reflow.debug=true" in KWin's environment.
Q_LOGGING_CATEGORY(lcReflow, "rekta.reflow", QtWarningMsg)

namespace KWin
{

// As much of a picture as KWin still draws and nobody sees.
static constexpr qreal unseen = 1e-4;

static bool inHand(const EffectWindow *w)
{
    return w->isUserMove() || w->isUserResize();
}

// KWin gives a layer surface of a namespace it does not know the type of a normal window; only its class tells.
static bool isProgramWindow(const EffectWindow *w)
{
    const bool window = w->isManaged() && (w->isNormalWindow() || w->isDialog() || w->isUtility());
    return window && !w->window()->isInternal() && !w->window()->inherits("KWin::LayerShellV1Window");
}

// An X11 window has its new frame at once and the program's picture of that size later; under Wayland the frame waits
// for the picture.
static bool hasDrawnItsSize(const EffectWindow *w)
{
    const SurfaceInterface *surface = w->window()->surface();
    return surface && same(surface->size(), w->window()->bufferGeometry().size());
}

// Windows that something other than the hand re-arranges, by tiling, maximising, restoring or a key, glide to their new
// places by Rekta's "Resize and re-flow" (WindowGlide in the shell's Rekta module). KWin says what a window is asked for
// before its program has drawn it, so every window of one re-arrangement sets off in the same frame, and none waits for
// another's program. One that only moves takes its picture along. One that changes its size is a box in the colour of its
// content, or with its last picture in it as long as it changes little; its new picture stands where the window ends,
// cut off at the box, and fades in at the end of the way. Nothing is ever drawn scaled.
//
// It draws after rekta-fadeback and KWin's blur, in the window's own space, so a window behind the Start glides stepped
// back; rekta-fadeback blurs behind the box of a see-through window where GlidingBoxRole says it is.
//
// A new window stays out of sight until the windows on its screen have made room and it has the size it is asked for.
//
// ponytail: KWin's own blur, which a program asks for behind its window, follows a window that moves and rests while one
// changes its size. Should that show, give rekta-fadeback's blur to those windows too.
class ReflowEffect : public Effect
{
    Q_OBJECT

public:
    ReflowEffect();
    ~ReflowEffect() override;

    void prePaintScreen(ScreenPrePaintData &data) override;
    void postPaintScreen() override;
    void prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data) override;
    bool paintWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask,
                     const Region &deviceRegion, WindowPaintData &data) override;
    bool drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask,
                    const Region &deviceRegion, WindowPaintData &data) override;
    bool isActive() const override;
    bool blocksDirectScanout() const override;
    int requestedEffectChainPosition() const override;

private:
    using Glides = std::unordered_map<EffectWindow *, Glide>;

    void watch(EffectWindow *w);
    void arrive(EffectWindow *w);
    bool mayShow(const EffectWindow *w) const;
    bool glidesOn(const LogicalOutput *screen) const;
    void showNewcomers();
    void show(EffectWindow *w);
    bool mayMove(const EffectWindow *w) const;
    bool mayGlide(const EffectWindow *w) const;
    void rearranged(EffectWindow *w);
    void setOff(EffectWindow *w, const RectF &target);
    void redirect(EffectWindow *w, Glide &glide, const RectF &target);
    void head(EffectWindow *w, Glide &glide, const RectF &target);
    void frameChanged(EffectWindow *w);
    void heed(EffectWindow *w);
    void resize(EffectWindow *w, Glide &glide, const RectF &target);
    bool takePicture(EffectWindow *w, Glide &glide, const RectF &shown);
    Glides::iterator end(Glides::iterator it);
    void endAll();
    void drop(EffectWindow *w);
    void endHindered();
    void tellBlur(EffectWindow *w, const Glide &glide) const;
    void goOn(EffectWindow *w, Glide &glide);
    void wakeAsPatienceEnds(EffectWindow *w, Glide &glide);
    void repaint(const EffectWindow *w, const Glide &glide) const;
    RectF shownBox(const EffectWindow *w, const Glide &glide) const;

    QObject *m_rules;
    BoxPainter m_painter;
    Glides m_glides;
    // Each kept off planes of its own, where it would show.
    std::unordered_map<EffectWindow *, ItemEffect> m_newcomers;
};

ReflowEffect::ReflowEffect()
    : m_rules(effects->qmlEngine()->singletonInstance<QObject *>("Rekta", "WindowGlide"))
{
    if (!m_rules) {
        qWarning("rekta-reflow: the Rekta module is not on KWin's QML import path");
        return;
    }
    connect(effects, &EffectsHandler::windowAdded, this, [this](EffectWindow *w) {
        watch(w);
        arrive(w);
    });
    connect(effects, &EffectsHandler::windowClosed, this, &ReflowEffect::drop);
    connect(effects, &EffectsHandler::windowDeleted, this, &ReflowEffect::drop);
    connect(effects, &EffectsHandler::desktopChanged, this, &ReflowEffect::endAll);
    // KWin says this once it has fitted every window to the changed screens, before the next frame.
    connect(effects, &EffectsHandler::virtualScreenGeometryChanged, this, &ReflowEffect::endAll);
    for (EffectWindow *w : effects->stackingOrder()) {
        watch(w);
    }
}

ReflowEffect::~ReflowEffect()
{
    endAll();
    while (!m_newcomers.empty()) {
        show(m_newcomers.begin()->first);
    }
}

void ReflowEffect::watch(EffectWindow *w)
{
    connect(w->window(), &Window::frameGeometryAboutToChange, this, [this, w] {
        rearranged(w);
    });
    connect(w->window(), &Window::frameGeometryChanged, this, [this, w] {
        frameChanged(w);
    });
    // A program that keeps the size it has changes no frame, so only its commit tells. KWin's window has heard it first.
    if (const SurfaceInterface *surface = w->window()->surface()) {
        connect(surface, &SurfaceInterface::committed, this, [this, w] {
            heed(w);
        });
    }
}

// Every new window waits until KWin is about to draw it, and longer only while others make room or it is asked for another
// size (motion.md:394). It is shown in time in any case: a program that never draws the size must not stay unseen.
void ReflowEffect::arrive(EffectWindow *w)
{
    if (!mayMove(w)) {
        return;
    }
    m_newcomers.emplace(w, ItemEffect(w->windowItem()));
    w->setData(GlidingBoxRole, QRectF());
    const auto patience = std::chrono::milliseconds(m_rules->property("newcomerWait").toInt());
    QTimer::singleShot(patience, this, [this, w = QPointer(w)] {
        show(w);
    });
}

bool ReflowEffect::mayShow(const EffectWindow *w) const
{
    const bool standsInItsSize = same(w->size(), w->window()->moveResizeGeometry().size()) && hasDrawnItsSize(w);
    return !mayMove(w) || (standsInItsSize && !glidesOn(w->screen()));
}

bool ReflowEffect::glidesOn(const LogicalOutput *screen) const
{
    return std::ranges::any_of(m_glides, [screen](const auto &gliding) {
        return gliding.second.from.united(gliding.second.to).intersects(RectF(screen->geometry()));
    });
}

void ReflowEffect::showNewcomers()
{
    std::vector<EffectWindow *> ready;
    for (const auto &[w, held] : m_newcomers) {
        if (mayShow(w)) {
            ready.push_back(w);
        }
    }
    for (EffectWindow *w : ready) {
        show(w);
    }
}

void ReflowEffect::show(EffectWindow *w)
{
    const auto it = m_newcomers.find(w);
    if (it == m_newcomers.end()) {
        return;
    }
    m_newcomers.erase(it);
    w->setData(GlidingBoxRole, QVariant());
    effects->addRepaint(w->expandedGeometry());
    qCDebug(lcReflow) << "shows" << w->window()->caption() << w->frameGeometry() << "with others gliding" << !m_glides.empty();
}

// Entering and leaving full screen is a movement of its own (motion.md:395), and what the hand moves follows the hand
// (motion.md:397).
bool ReflowEffect::mayMove(const EffectWindow *w) const
{
    const Window *window = w->window();
    const bool fullScreen = window->isFullScreen() || window->isRequestedFullScreen();
    return effects->animationTimeFactor() > 0 && isProgramWindow(w) && !fullScreen && !inHand(w);
}

bool ReflowEffect::mayGlide(const EffectWindow *w) const
{
    const bool seen = w->window()->readyForPainting() && w->isVisible() && w->isOnCurrentDesktop() && !w->isMinimized();
    const bool covered = effects->activeFullScreenEffect() || effects->isScreenLocked();
    return mayMove(w) && seen && !covered;
}

// KWin has set what it asks of the window and not yet changed its frame.
void ReflowEffect::rearranged(EffectWindow *w)
{
    if (m_newcomers.contains(w)) {
        return;
    }
    if (!mayGlide(w)) {
        drop(w);
        return;
    }
    const RectF target = w->window()->moveResizeGeometry();
    const auto it = m_glides.find(w);
    if (it != m_glides.end()) {
        redirect(w, it->second, target);
    } else if (!same(w->frameGeometry(), target)) {
        setOff(w, target);
    }
}

void ReflowEffect::setOff(EffectWindow *w, const RectF &target)
{
    const RectF frame = w->frameGeometry();
    const bool resizes = !same(frame.size(), target.size());
    Glide glide(m_rules, frame);
    if (resizes && !takePicture(w, glide, frame)) {
        return;
    }
    glide.aim(target, frame);
    glide.held = ItemEffect(w->windowItem());
    Glide &gliding = m_glides.emplace(w, std::move(glide)).first->second;
    resize(w, gliding, target);
    tellBlur(w, gliding);
    repaint(w, gliding);
    qCDebug(lcReflow) << "sets off" << w->window()->caption() << frame << "to" << target << "keeps its picture" << gliding.keepsPicture;
}

// A tiling script asks for the same place several times over.
void ReflowEffect::redirect(EffectWindow *w, Glide &glide, const RectF &target)
{
    if (same(glide.to, target)) {
        return;
    }
    const bool growsOnTheWay = !glide.resizes && !same(w->frameGeometry().size(), target.size());
    const bool pictureComes = glide.resizes && glide.pictureShown() > 0;
    if ((growsOnTheWay || pictureComes) && !takePicture(w, glide, shownBox(w, glide))) {
        drop(w);
        return;
    }
    head(w, glide, target);
}

// From where the box shows, once it has been seen on its way.
void ReflowEffect::head(EffectWindow *w, Glide &glide, const RectF &target)
{
    if (glide.seen()) {
        glide.turn(target, w->frameGeometry());
    } else {
        glide.aim(target, w->frameGeometry());
    }
    resize(w, glide, target);
    tellBlur(w, glide);
    repaint(w, glide);
    qCDebug(lcReflow) << "turns" << w->window()->caption() << "at" << glide.from << "to" << target;
}

// The window's own size decides, not the box's on its way.
void ReflowEffect::resize(EffectWindow *w, Glide &glide, const RectF &target)
{
    if (!glide.picture.texture) {
        w->setData(WindowForceBlurRole, true);
        return;
    }
    w->setData(WindowForceBlurRole, QVariant());
    glide.resizes = true;
    bool keeps = false;
    const QSizeF size = glide.picture.size;
    QMetaObject::invokeMethod(m_rules, "keepsPicture", qReturnArg(keeps), double(size.width()), double(size.height()),
                              double(target.width()), double(target.height()));
    glide.keepsPicture = glide.keepsPicture && keeps;
}

// What shows of the window at `shown` becomes its last picture. The blur behind it stays out of it. A graphics reset
// leaves no GL context to take it with, and the window jumps.
bool ReflowEffect::takePicture(EffectWindow *w, Glide &glide, const RectF &shown)
{
    if (!effects->makeOpenGLContextCurrent()) {
        return false;
    }
    w->setData(GlidingBoxRole, QRectF());
    const bool taken = m_painter.take(glide.picture, w, shown);
    glide.keepsPicture = true;
    if (!taken) {
        w->setData(GlidingBoxRole, QVariant());
    }
    return taken;
}

void ReflowEffect::frameChanged(EffectWindow *w)
{
    const auto it = m_glides.find(w);
    if (it != m_glides.end() && inHand(w)) {
        end(it);
        return;
    }
    if (it != m_glides.end()) {
        repaint(w, it->second);
    }
    heed(w);
}

// KWin sets what it asks of the window to the frame the window has once its program has answered all it was asked, also
// with a size of its own; until then the two differ. Only when the window is asked back to the frame it still has do they
// agree too early: a size asked for in between may yet come, and the box then turns to it.
void ReflowEffect::heed(EffectWindow *w)
{
    if (m_newcomers.contains(w)) {
        effects->addRepaint(w->expandedGeometry());
        return;
    }
    const auto it = m_glides.find(w);
    if (it == m_glides.end()) {
        return;
    }
    Glide &glide = it->second;
    const RectF frame = w->frameGeometry();
    const bool answered = same(frame, w->window()->moveResizeGeometry());
    if (!answered && !glide.gaveUp) {
        glide.await();
        return;
    }
    if (glide.hasAnswer(frame)) {
        return;
    }
    if (same(frame, glide.to) || !glide.resizes) {
        glide.answer(frame);
        repaint(w, glide);
        return;
    }
    if (!glide.seen() && same(frame, glide.from)) {
        end(it);
        return;
    }
    head(w, glide, frame);
}

// The textures go with the glide, which may end outside a frame, with no GL context current. Where none can be had, they
// are lost with it, and KWin's texture deletes nothing.
ReflowEffect::Glides::iterator ReflowEffect::end(Glides::iterator it)
{
    effects->makeOpenGLContextCurrent();
    EffectWindow *w = it->first;
    w->setData(GlidingBoxRole, QVariant());
    w->setData(WindowForceBlurRole, QVariant());
    repaint(w, it->second);
    return m_glides.erase(it);
}

void ReflowEffect::endAll()
{
    for (auto it = m_glides.begin(); it != m_glides.end();) {
        it = end(it);
    }
}

void ReflowEffect::drop(EffectWindow *w)
{
    show(w);
    if (const auto it = m_glides.find(w); it != m_glides.end()) {
        end(it);
    }
}

// Minimised, taken in hand, gone to full screen or covered on the way, a window is where it is at once.
void ReflowEffect::endHindered()
{
    for (auto it = m_glides.begin(); it != m_glides.end();) {
        it = mayGlide(it->first) ? std::next(it) : end(it);
    }
}

// On the pixels of its screen, so that a picture gliding along stays sharp.
RectF ReflowEffect::shownBox(const EffectWindow *w, const Glide &glide) const
{
    return snapToPixels(glide.box(), w->screen()->scale());
}

void ReflowEffect::tellBlur(EffectWindow *w, const Glide &glide) const
{
    w->setData(GlidingBoxRole, QRectF(shownBox(w, glide)));
}

void ReflowEffect::prePaintScreen(ScreenPrePaintData &data)
{
    endHindered();
    const auto presentation = data.screen->backendOutput()->renderLoop()->nextPresentationTimestamp();
    for (auto &[w, glide] : m_glides) {
        glide.advance(presentation, hasDrawnItsSize(w));
        tellBlur(w, glide);
    }
    showNewcomers();
    effects->prePaintScreen(data);
}

void ReflowEffect::postPaintScreen()
{
    for (auto it = m_glides.begin(); it != m_glides.end();) {
        auto &[w, glide] = *it;
        if (glide.over()) {
            qCDebug(lcReflow) << "arrived" << w->window()->caption() << w->frameGeometry();
            it = end(it);
            continue;
        }
        goOn(w, glide);
        ++it;
    }
    showNewcomers();
    effects->postPaintScreen();
}

// While a box waits for its program nothing changes on screen, so nothing is drawn: the program's picture, or the end of
// the patience, brings the next frame.
void ReflowEffect::goOn(EffectWindow *w, Glide &glide)
{
    if (glide.waits() && glide.patience() > 0) {
        wakeAsPatienceEnds(w, glide);
        return;
    }
    if (glide.waits()) {
        qCDebug(lcReflow) << "gives up on" << w->window()->caption();
        glide.giveUp(w->frameGeometry());
    }
    repaint(w, glide);
}

void ReflowEffect::wakeAsPatienceEnds(EffectWindow *w, Glide &glide)
{
    if (glide.wakes) {
        return;
    }
    glide.wakes = true;
    const auto left = std::chrono::milliseconds(int(std::ceil(glide.patience())));
    QTimer::singleShot(left, this, [this, w = QPointer(w)] {
        if (const auto it = m_glides.find(w); it != m_glides.end()) {
            it->second.wakes = false;
            repaint(it->first, it->second);
        }
    });
}

// All of the window's way with its shadow.
void ReflowEffect::repaint(const EffectWindow *w, const Glide &glide) const
{
    const RectF frame = w->frameGeometry();
    const qreal shadow = std::max(glide.picture.reach, distance(w->expandedGeometry(), frame));
    effects->addRepaint(glide.from.united(glide.to).united(frame).grownBy(QMarginsF(shadow, shadow, shadow, shadow)));
}

void ReflowEffect::prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data)
{
    if (m_newcomers.contains(w)) {
        data.setTranslucent();
    }
    if (m_glides.contains(w)) {
        data.setTransformed();
        data.setTranslucent();
    }
    effects->prePaintWindow(view, w, data);
}

// KWin draws the window from its position on, so the way from there to its box is a shift, as far as a window stepping
// back is scaled.
bool ReflowEffect::paintWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w,
                               int mask, const Region &deviceRegion, WindowPaintData &data)
{
    if (m_newcomers.contains(w)) {
        return true;
    }
    if (const auto it = m_glides.find(w); it != m_glides.end()) {
        const QPointF way = shownBox(w, it->second).topLeft() - w->pos();
        data += QPointF(way.x() * data.xScale(), way.y() * data.yScale());
    }
    return effects->paintWindow(renderTarget, viewport, w, mask, deviceRegion, data);
}

bool ReflowEffect::drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w,
                              int mask, const Region &deviceRegion, WindowPaintData &data)
{
    const auto it = m_glides.find(w);
    if (it == m_glides.end() || !it->second.resizes) {
        return effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion, data);
    }
    Glide &glide = it->second;
    const RectF box = shownBox(w, glide);
    const qreal shown = glide.pictureShown();
    double under = 1;
    QMetaObject::invokeMethod(m_rules, "under", qReturnArg(under), double(data.opacity()), double(shown));
    QMatrix4x4 matrix = viewport.projectionMatrix();
    matrix.translate(std::round(w->x() * viewport.scale()), std::round(w->y() * viewport.scale()));
    m_painter.draw(renderTarget, viewport, deviceRegion, matrix * data.toMatrix(viewport.scale()), glide.picture,
                   box.size(), glide.keepsPicture, under, data.brightness());
    if (!(shown > 0) && !glide.takesFirstLook()) {
        return true;
    }
    const RectF drawn(w->pos() + QPointF(data.xTranslation(), data.yTranslation()),
                      QSizeF(box.width() * data.xScale(), box.height() * data.yScale()));
    const QPointF way = box.topLeft() - w->pos();
    WindowPaintData atItsEnd = data;
    atItsEnd += QPointF(-way.x() * data.xScale(), -way.y() * data.yScale());
    atItsEnd.multiplyOpacity(std::max(shown, unseen));
    return effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion & viewport.mapToDeviceCoordinatesAligned(drawn), atItsEnd);
}

bool ReflowEffect::isActive() const
{
    return !m_glides.empty() || !m_newcomers.empty();
}

// Each gliding window keeps itself off planes and scanout.
bool ReflowEffect::blocksDirectScanout() const
{
    return false;
}

// After rekta-fadeback, which has no place of its own, and KWin's blur at 20.
int ReflowEffect::requestedEffectChainPosition() const
{
    return 30;
}

KWIN_EFFECT_FACTORY(ReflowEffect, "metadata.json")

} // namespace KWin

#include "reflow.moc"
