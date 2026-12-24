#include "seethrough.h"

#include "core/backendoutput.h"
#include "core/output.h"
#include "core/renderloop.h"
#include "effect/effect.h"
#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "options.h"
#include "wayland/clientconnection.h"
#include "wayland/layershell_v1.h"
#include "wayland/surface.h"
#include "wayland_server.h"
#include "window.h"
#include "workspace.h"

#include <QAction>
#include <QApplication>
#include <QDBusConnection>
#include <QHash>
#include <QMenu>
#include <QPointer>
#include <QQmlEngine>
#include <QUuid>
#include <QVector2D>

#include <algorithm>
#include <array>
#include <optional>
#include <utility>

using namespace std::chrono_literals;

namespace KWin
{

static LogicalOutput *primaryScreen()
{
    return workspace()->outputOrder().value(0);
}

// The splash by its program, as KWin's own login effect knows it: the layer surface that names it is gone by the time
// it closes, and may have come before this effect loaded. Nix runs a wrapped program as .<name>-wrapped.
static bool isSplash(const EffectWindow *w)
{
    const QString program = w->window()->resourceName();
    return program == QLatin1StringView("ksplashqml") || program == QLatin1StringView(".ksplashqml-wrapped");
}

// How far the windows have stepped back behind one of the shell's layer surfaces, 0 in front and 1 all the way back:
// they step back while it holds the keyboard and come forward once it hands the keyboard over or goes.
struct Retreat {
    // The surface's namespace, and the shell's rule for where the windows are a while after they set off.
    const char *scope;
    const char *rule;
    QPointer<LayerSurfaceV1Interface> surface;
    bool keyboard = false;
    bool handOverUnconfirmed = false;
    std::optional<std::chrono::nanoseconds> setOffAt;
    // The time since they set off from `from` towards `to`: from `base` on, running forward (1), held (0) or back (-1).
    std::chrono::nanoseconds base = 0ns;
    int pace = 1;
    std::chrono::nanoseconds elapsed = 0ns;
    qreal from = 0;
    qreal to = 0;
    qreal progress = 0;

    // Forward to `to`, held where they are, or back the way they came to `from`.
    qreal heading() const
    {
        return pace > 0 ? to : pace < 0 ? from : progress;
    }

    bool moving() const
    {
        return progress != heading();
    }

    bool active() const
    {
        return progress > 0 || heading() > 0;
    }
};

// Three fingers swiping one way on the touchpad. KWin triggers the action as they let go, and also as it drops the swipe,
// before it has moved, for heading the other way.
struct TouchpadSwipe {
    QAction letGo;
    bool moving = false;
};

// A finger swiping in from one edge of the primary screen. KWin triggers the action as it lets go.
struct TouchEdge {
    ElectricBorder border;
    QAction letGo;
    bool fingerDown = false;
    bool held = false;
};

// A window that far back.
struct Look {
    qreal scale = 1;
    qreal brightness = 1;
};

// The splash's windows, held after ksplashqml has closed them while they fade.
struct Splash {
    QHash<EffectWindow *, EffectWindowDeletedRef> windows;
    std::optional<std::chrono::nanoseconds> closedAt;
    qreal opacity = 1;
};

// The windows on the primary screen step back while the Start is open, smaller about the screen's centre and dimmed,
// and the Start's surface fades in over them with its glass and blur. As the session is left, the windows on every
// screen step back the same way behind a clear surface. Either surface sets them off by taking the keyboard and brings
// them forward by handing it over. After login the splash fades onto the shell's ground. How far and how fast come
// from the shell's Rekta module. A sheet's surface, shaded and blurred behind, shows by the opacity the shell gives its
// namespace, so KWin's blur fades with the shading.
//
// A finger swiping up from the bottom edge of the primary screen opens the Start: the effect holds that edge while the
// Start is gone, tells the shell over D-Bus how far up the finger has come and when it lets go, and the shell sets the
// windows on the opening's timeline; a finger drawing the open Start down, which the shell has itself, sets them on the
// closing's. KWin swallows a second finger and reports a cancelled touch as a release. Three fingers swiping up on the
// touchpad do what that finger does, and swiping down what the finger drawing the Start down does: the effect tells
// the shell how far of KWin's whole swipe they have come and when they let go.
//
// A finger swiping in from the right edge of the primary screen, and three fingers swiping left on the touchpad, draw
// the side panel in; three fingers swiping right draw it out. The shell tells the effect whether the panel shows: the
// right edge is held only while it does not, so a finger on the open panel's own edge reaches the panel.
//
// KWin hands the keyboard of the active window that goes to the next window in its focus chain, which holds no dock:
// a layer surface going over the open Start would hand it to an app. While the Start asks for the keyboard, the effect
// hands it to the Start instead, as KWin tells effects of a window closing before it looks for the next one. A shell
// surface that stops asking for the keyboard while it stays, as the toasts' does as a toast the key reached leaves,
// would keep it: KWin moves it on only from a window that goes. The effect moves it on as if that surface went.
//
// Under KWin's mouse precedence (next focus prefers mouse) the next window, as one goes and on a desktop switch, is the
// topmost under the pointer, mostly a surface of the shell that takes no keys, and KWin then activates none. The effect
// then activates the window under the pointer as if the shell's surfaces were not there, else the next in the focus
// chain.
//
// The shell's popups come with their own fade and go at once, as Rekta's floating surfaces do: the effect holds each
// from KWin's other effects, which would fade it in and out once more.
//
// The Start opens KWin's own window menu for a window it shows. KWin's surfaces, that menu among them, stand over the
// windows as the shell's do and never step back.
//
// Other programs' windows show what lies behind them as the person chose, blurred; SeeThrough draws them so.
class FadeBackEffect : public Effect
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.rekta.FadeBack")

public:
    FadeBackEffect();
    ~FadeBackEffect() override;

    void prePaintScreen(ScreenPrePaintData &data) override;
    bool paintScreen(const RenderTarget &renderTarget, const RenderViewport &viewport, int mask, const Region &deviceRegion,
                     LogicalOutput *screen) override;
    void postPaintScreen() override;
    void prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data) override;
    bool paintWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask,
                     const Region &deviceRegion, WindowPaintData &data) override;
    bool drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w, int mask,
                    const Region &deviceRegion, WindowPaintData &data) override;
    bool isActive() const override;
    bool blocksDirectScanout() const override;

public Q_SLOTS:
    // The windows behind the Start stand `elapsed` ms into its opening and go on from there: on (1), held (0) or back
    // to its beginning (-1).
    Q_SCRIPTABLE void setStartAt(double elapsed, int pace);
    // The same on their way forward as the Start closes back, from all the way back.
    Q_SCRIPTABLE void setStartOutAt(double elapsed, int pace);
    // The shell's layer surfaces of namespace `scope` show by `opacity` from now on, and KWin's blur behind them by its
    // square: a sheet's surface fades its blur with its shading this way.
    Q_SCRIPTABLE void setSheetOpacity(const QString &scope, double opacity);
    // The side panel shows, on any screen.
    Q_SCRIPTABLE void setPanelShown(bool shown);
    // KWin's window menu for the window with the UUID `window`, its top left corner at (`x`, `y`) on the screens.
    Q_SCRIPTABLE void showWindowMenu(const QString &window, int x, int y);
    // Other programs' windows show what lies behind them by `opacity`: `mode` none, inactive or all.
    Q_SCRIPTABLE void setSeeThrough(const QString &mode, double opacity);
    // The spec's version of the build in tag form, as its starter gives it the shell: KWin keeps the effect it loaded
    // until the next login, also after an update has brought the shell a newer one.
    Q_SCRIPTABLE QString version() const;

Q_SIGNALS:
    // The effect has come, as KWin starts or loads it anew: its methods and version may have changed.
    Q_SCRIPTABLE void loaded();
    // A finger on the bottom edge of the primary screen is `distance` px above where it set down.
    Q_SCRIPTABLE void fingerMoved(double distance);
    Q_SCRIPTABLE void fingerLetGo();
    // Three fingers on the touchpad `progress` of their way up or down, KWin's whole swipe being 1, and as they let go.
    Q_SCRIPTABLE void touchpadUp(double progress);
    Q_SCRIPTABLE void touchpadUpLetGo();
    Q_SCRIPTABLE void touchpadDown(double progress);
    Q_SCRIPTABLE void touchpadDownLetGo();
    Q_SCRIPTABLE void touchpadLeft(double progress);
    Q_SCRIPTABLE void touchpadLeftLetGo();
    Q_SCRIPTABLE void touchpadRight(double progress);
    Q_SCRIPTABLE void touchpadRightLetGo();
    // A finger on the right edge of the primary screen is `distance` px left of where it set down.
    Q_SCRIPTABLE void edgeFingerMoved(double distance);
    Q_SCRIPTABLE void edgeFingerLetGo();

private:
    void watch(LayerSurfaceV1Interface *layer);
    void follow(Retreat &retreat, LayerSurfaceV1Interface *layer);
    void committed(Retreat &retreat, bool keyboard, bool takesInput);
    void head(Retreat &retreat, qreal target);
    void run(Retreat &retreat, std::chrono::nanoseconds from, int pace);
    void setStartOn(qreal from, qreal to, double elapsed, int pace);
    void tearDown(Retreat &retreat);
    void advance(Retreat &retreat, std::chrono::nanoseconds presentation);
    qreal progress(const Retreat &retreat) const;
    Look look(qreal progress) const;
    void step();
    void fadeStart(qreal opacity) const;
    void fadeSheet(const QString &scope) const;
    bool stepsBack(const EffectWindow *w) const;
    void stepBack(EffectWindow *w, WindowPaintData &data) const;
    bool windowsYield() const;
    bool moving() const;
    void holdSplash(EffectWindow *w);
    void keepKeyboardOnStart(EffectWindow *w);
    void handKeyboardOn(LayerSurfaceV1Interface *layer);
    void lookPastShell();
    void activatePastShell();
    Window *windowUnderPointer() const;
    void holdShellPopup(EffectWindow *w);
    void handOverWhenChosen(QMenu *menu, Window *window);
    void fadeSplash(std::chrono::nanoseconds presentation);
    bool fading() const;
    void holdEdges();
    void hold(TouchEdge &edge, bool wanted, void (FadeBackEffect::*moved)(double));
    void takeEdge(TouchEdge &edge, void (FadeBackEffect::*letGo)());
    void takeSwipe(SwipeDirection direction, TouchpadSwipe &swipe, void (FadeBackEffect::*moved)(double),
                   void (FadeBackEffect::*letGo)());

    template<typename... Args>
    qreal rule(const char *name, Args... args) const
    {
        double result = 0;
        QMetaObject::invokeMethod(m_rules, name, qReturnArg(result), double(args)...);
        return result;
    }

    QObject *m_rules;
    SeeThrough m_seeThrough{effects->qmlEngine()->singletonInstance<QObject *>("Rekta", "SeeThrough")};
    // Each a spelling of "dock" of its own: KWin types the shell's surfaces by the namespace lowercased.
    Retreat m_start{"dOck", "progress"};
    Retreat m_leave{"doCk", "leaveProgress"};
    // The shell's client, known by the app bar's surface, which it makes as it starts.
    QPointer<ClientConnection> m_shell;
    Look m_onPrimary;
    Look m_elsewhere;
    Splash m_splash;
    // The latest layer surface of each namespace, and the opacity the shell gives a sheet's: each sheet surface has a
    // namespace of its own and lies on one screen.
    QHash<QString, QPointer<LayerSurfaceV1Interface>> m_layers;
    QHash<QString, qreal> m_sheetOpacity;
    TouchEdge m_bottomEdge{ElectricBottom};
    TouchEdge m_rightEdge{ElectricRight};
    bool m_panelShown = false;
    TouchpadSwipe m_swipeUp;
    TouchpadSwipe m_swipeDown;
    TouchpadSwipe m_swipeLeft;
    TouchpadSwipe m_swipeRight;
};

FadeBackEffect::FadeBackEffect()
    : m_rules(effects->qmlEngine()->singletonInstance<QObject *>("Rekta", "FadeBack"))
{
    if (!m_rules) {
        qWarning("rekta-fadeback: the Rekta module is not on KWin's QML import path");
        return;
    }
    // ponytail: a surface made before the effect loads goes unseen until the shell makes it anew; the rekta session loads
    // the effect before the shell starts.
    QDBusConnection::sessionBus().registerObject(QStringLiteral("/RektaFadeBack"), this, QDBusConnection::ExportScriptableContents);
    connect(waylandServer()->findChild<LayerShellV1Interface *>(), &LayerShellV1Interface::surfaceCreated,
            this, &FadeBackEffect::watch);
    connect(effects, &EffectsHandler::windowClosed, this, &FadeBackEffect::holdSplash);
    connect(effects, &EffectsHandler::windowClosed, this, &FadeBackEffect::keepKeyboardOnStart);
    connect(effects, &EffectsHandler::windowActivated, this, [this](EffectWindow *active) {
        if (!active) {
            lookPastShell();
        }
    });
    // Back on a desktop from one where none was active, KWin settles on none once more and says nothing.
    connect(effects, &EffectsHandler::desktopChanged, this, &FadeBackEffect::lookPastShell);
    connect(effects, &EffectsHandler::windowAdded, this, &FadeBackEffect::holdShellPopup);
    connect(effects, &EffectsHandler::screenRemoved, &m_seeThrough, &SeeThrough::forget);
    takeEdge(m_bottomEdge, &FadeBackEffect::fingerLetGo);
    takeEdge(m_rightEdge, &FadeBackEffect::edgeFingerLetGo);
    // ponytail: KWin owns every press in the outer 8 px of an edge it holds, so while the panel is away a finger there
    // reaches no window (a scrollbar's outer rim, say). Should that matter, ask KWin for a narrower touch target.
    holdEdges();
    // ponytail: KWin runs every swipe of a finger count and direction together; with more than one row of virtual
    // desktops its own three fingers up and down switch the desktop as well, with more than one column its three and
    // four fingers left and right, and nothing in its config turns that off. The shell follows no desktops; should it
    // matter, take another finger count or direction here.
    takeSwipe(SwipeDirection::Up, m_swipeUp, &FadeBackEffect::touchpadUp, &FadeBackEffect::touchpadUpLetGo);
    takeSwipe(SwipeDirection::Down, m_swipeDown, &FadeBackEffect::touchpadDown, &FadeBackEffect::touchpadDownLetGo);
    takeSwipe(SwipeDirection::Left, m_swipeLeft, &FadeBackEffect::touchpadLeft, &FadeBackEffect::touchpadLeftLetGo);
    takeSwipe(SwipeDirection::Right, m_swipeRight, &FadeBackEffect::touchpadRight, &FadeBackEffect::touchpadRightLetGo);
    Q_EMIT loaded();
}

FadeBackEffect::~FadeBackEffect()
{
    fadeStart(1);
    for (const QString &scope : m_sheetOpacity.keys()) {
        m_sheetOpacity.insert(scope, 1);
        fadeSheet(scope);
    }
}

void FadeBackEffect::watch(LayerSurfaceV1Interface *layer)
{
    for (Retreat *retreat : {&m_start, &m_leave}) {
        if (layer->scope() == QLatin1StringView(retreat->scope)) {
            follow(*retreat, layer);
        }
    }
    if (layer->scope() == QLatin1StringView("docK")) {
        m_shell = layer->surface()->client();
    }
    connect(layer, &LayerSurfaceV1Interface::acceptsFocusChanged, this, [this, layer] {
        handKeyboardOn(layer);
    });
    // KWin has made the surface's window by now, before its first frame; Qt makes a new surface for each showing.
    m_layers.insert(layer->scope(), layer);
    fadeSheet(layer->scope());
}

void FadeBackEffect::follow(Retreat &retreat, LayerSurfaceV1Interface *layer)
{
    retreat.surface = layer;
    retreat.keyboard = false;
    // Qt hides a window by destroying its layer surface and committing once more on the wl_surface, which outlives it.
    connect(layer->surface(), &SurfaceInterface::committed, this, [this, &retreat, layer = QPointer(layer)] {
        if (layer) {
            committed(retreat, layer->acceptsFocus(), !layer->surface()->input().isEmpty());
        }
    });
    // KWin forgets the keyboard of a surface that goes, unmapped or destroyed, without a word.
    connect(layer->surface(), &SurfaceInterface::unmapped, this, [this, &retreat] {
        tearDown(retreat);
    });
    connect(layer, &LayerSurfaceV1Interface::aboutToBeDestroyed, this, [this, &retreat] {
        tearDown(retreat);
    });
}

// To ask for the keyboard anew, a surface goes without it for a single commit and goes on taking input. So a hand-over
// holds the windows where they are until the surface's next commit still goes without, unless the surface takes no
// input any more: then it has gone, as the Start does at once under reduced motion.
void FadeBackEffect::committed(Retreat &retreat, bool keyboard, bool takesInput)
{
    const bool changed = keyboard != retreat.keyboard;
    retreat.keyboard = keyboard;
    retreat.handOverUnconfirmed = changed && !keyboard && takesInput;
    if (changed) {
        head(retreat, keyboard ? 1 : 0);
    }
}

void FadeBackEffect::setStartAt(double elapsed, int pace)
{
    setStartOn(0, 1, elapsed, pace);
}

void FadeBackEffect::setStartOutAt(double elapsed, int pace)
{
    setStartOn(1, 0, elapsed, pace);
}

void FadeBackEffect::setStartOn(qreal from, qreal to, double elapsed, int pace)
{
    if (!(elapsed >= 0) || pace < -1 || pace > 1) {
        return;
    }
    m_start.from = from;
    m_start.to = to;
    run(m_start, std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::duration<double, std::milli>(elapsed)), pace);
}

// Windows already bound there, as a finger's opening holds them, go on from where they stand rather than anew.
void FadeBackEffect::head(Retreat &retreat, qreal target)
{
    if (target == retreat.to) {
        run(retreat, retreat.elapsed, 1);
        return;
    }
    retreat.from = retreat.progress;
    retreat.to = target;
    run(retreat, 0ns, 1);
}

void FadeBackEffect::run(Retreat &retreat, std::chrono::nanoseconds from, int pace)
{
    retreat.base = from;
    retreat.pace = pace;
    retreat.elapsed = from;
    retreat.setOffAt.reset();
    step();
    effects->addRepaintFull();
}

void FadeBackEffect::tearDown(Retreat &retreat)
{
    retreat.keyboard = false;
    retreat.handOverUnconfirmed = false;
    retreat.pace = 1;
    retreat.from = 0;
    retreat.to = 0;
    step();
    effects->addRepaintFull();
}

// The time since the frame the windows set off in, as the primary screen presents its frames. KWin's AnimationClock
// counts whole milliseconds per frame, which would stretch a motion by a sixth at 144 Hz.
void FadeBackEffect::advance(Retreat &retreat, std::chrono::nanoseconds presentation)
{
    if (!retreat.moving()) {
        return;
    }
    if (!retreat.setOffAt) {
        retreat.setOffAt = presentation;
    }
    retreat.elapsed = std::max(0ns, retreat.base + retreat.pace * (presentation - *retreat.setOffAt));
}

// Under reduced motion the windows stand where they head at once.
qreal FadeBackEffect::progress(const Retreat &retreat) const
{
    if (retreat.handOverUnconfirmed) {
        return retreat.progress;
    }
    if (effects->animationTimeFactor() == 0) {
        return retreat.heading();
    }
    const double elapsed = std::chrono::duration<double, std::milli>(retreat.elapsed).count();
    return rule(retreat.rule, retreat.from, retreat.to, elapsed);
}

Look FadeBackEffect::look(qreal progress) const
{
    return {rule("scale", progress), rule("brightness", progress)};
}

// The windows on the primary screen stand as far back as the further of the two has taken them.
void FadeBackEffect::step()
{
    m_start.progress = progress(m_start);
    m_leave.progress = progress(m_leave);
    m_onPrimary = look(std::max(m_start.progress, m_leave.progress));
    m_elsewhere = look(m_leave.progress);
    fadeStart(m_start.progress);
    holdEdges();
}

// The window's own opacity, not the paint data's: KWin's blur follows it as well, and it holds once the effect rests
// at 0, until the shell has emptied the surface. ponytail: the glass goes with p, the blur with p² (KWin squares the
// opacity); should the blur lag visibly, set √p here and have the shell fade its glass by √p too.
void FadeBackEffect::fadeStart(qreal opacity) const
{
    if (Window *start = m_start.surface ? waylandServer()->findWindow(m_start.surface->surface()) : nullptr) {
        start->setOpacity(opacity);
    }
}

void FadeBackEffect::setSheetOpacity(const QString &scope, double opacity)
{
    if (!(opacity >= 0 && opacity <= 1)) {
        return;
    }
    m_sheetOpacity.insert(scope, opacity);
    fadeSheet(scope);
}

void FadeBackEffect::setPanelShown(bool shown)
{
    m_panelShown = shown;
    holdEdges();
}

void FadeBackEffect::setSeeThrough(const QString &mode, double opacity)
{
    m_seeThrough.set(mode, opacity);
}

QString FadeBackEffect::version() const
{
    return QString::fromLatin1(REKTA_VERSION);
}

void FadeBackEffect::showWindowMenu(const QString &window, int x, int y)
{
    Window *target = workspace()->findWindow(QUuid::fromString(window));
    if (!target) {
        return;
    }
    const QPoint at(x, y);
    workspace()->showWindowMenu(Rect(at, at), target);
    if (auto *menu = qobject_cast<QMenu *>(QApplication::activePopupWidget())) {
        handOverWhenChosen(menu, target);
    }
}

// Moving, resizing and full screen take the window in hand, so the Start closes forward and hands it over; KWin does
// them from its menu without activating the window, and blocks activation while it moves or resizes. Chosen here, the
// window is activated first: KWin queues the operation as the menu triggers. The menu hides before it triggers, so the
// hand-over is forgotten only on the next turn of the event loop.
void FadeBackEffect::handOverWhenChosen(QMenu *menu, Window *window)
{
    static constexpr std::array inHand{Options::MoveOp, Options::UnrestrictedMoveOp, Options::ResizeOp,
                                       Options::UnrestrictedResizeOp, Options::FullScreenOp};
    auto *handOver = new QObject(this);
    connect(menu, &QMenu::triggered, handOver, [window = QPointer(window)](QAction *chosen) {
        if (window && std::ranges::contains(inHand, chosen->data().toInt())) {
            workspace()->activateWindow(window);
        }
    });
    connect(menu, &QMenu::aboutToHide, handOver, &QObject::deleteLater, Qt::QueuedConnection);
}

// The window's own opacity, as for the Start: KWin's blur follows it, by its square.
void FadeBackEffect::fadeSheet(const QString &scope) const
{
    const LayerSurfaceV1Interface *layer = m_layers.value(scope);
    Window *sheet = layer ? waylandServer()->findWindow(layer->surface()) : nullptr;
    if (sheet && m_sheetOpacity.contains(scope)) {
        sheet->setOpacity(m_sheetOpacity.value(scope));
    }
}

// KWin gives a layer surface of a namespace it does not know the type of a normal window; only its class tells.
bool FadeBackEffect::stepsBack(const EffectWindow *w) const
{
    const bool layer = w->window()->inherits("KWin::LayerShellV1Window");
    const bool behind = w->screen() && ((w->screen() == primaryScreen() && m_start.active()) || m_leave.active());
    return !layer && !w->window()->isInternal() && !w->isLockScreen() && !w->isInputMethod() && behind;
}

// To the Start, the surface that leaves or the splash: they step back or show through it.
bool FadeBackEffect::windowsYield() const
{
    return m_start.active() || m_leave.active() || fading();
}

bool FadeBackEffect::moving() const
{
    return m_start.moving() || m_leave.moving();
}

// Once ksplashqml has closed the splash, it fades onto the shell's ground, which stands under it by then; under
// reduced motion it goes at once.
void FadeBackEffect::holdSplash(EffectWindow *w)
{
    if (!isSplash(w) || effects->animationTimeFactor() == 0) {
        return;
    }
    if (!fading()) {
        m_splash = {};
    }
    m_splash.windows.insert(w, EffectWindowDeletedRef(w));
    // glide, fade and scale close no window another effect holds; they leave the splash alone only by a class that the
    // wrapped program under Nix does not have.
    w->setData(WindowClosedGrabRole, QVariant::fromValue(static_cast<void *>(this)));
    effects->addRepaintFull();
}

// KWin moves the keyboard on only from the active window that goes (Workspace::activateNextWindow): once the Start is
// active, it stays there.
void FadeBackEffect::keepKeyboardOnStart(EffectWindow *w)
{
    Window *closing = w->window();
    Window *start = m_start.keyboard && m_start.surface ? waylandServer()->findWindow(m_start.surface->surface()) : nullptr;
    const bool overStart = start && closing != start && closing->inherits("KWin::LayerShellV1Window");
    if (overStart && closing == workspace()->activeWindow()) {
        workspace()->requestFocus(start);
    }
}

// KWin keeps the keyboard on a surface that stops asking for it: LayerShellV1Window::handleAcceptsFocusChanged only ever
// activates. The Start and the leave surface hand theirs over themselves, as their windows come forward.
void FadeBackEffect::handKeyboardOn(LayerSurfaceV1Interface *layer)
{
    Window *window = waylandServer()->findWindow(layer->surface());
    const bool handsOverItself = layer == m_start.surface || layer == m_leave.surface;
    const bool ofShell = m_shell && layer->surface()->client() == m_shell;
    if (layer->acceptsFocus() || handsOverItself || !ofShell || !window || window != workspace()->activeWindow()) {
        return;
    }
    keepKeyboardOnStart(window->effectWindow());
    workspace()->activateNextWindow(window);
}

// KWin settles on none in Workspace::activateNextWindow and activateWindowOnDesktop, as its candidate under the pointer
// takes no keys. It is still telling others, so the effect looks once that is done.
void FadeBackEffect::lookPastShell()
{
    if (options->isNextFocusPrefersMouse()) {
        QMetaObject::invokeMethod(this, &FadeBackEffect::activatePastShell, Qt::QueuedConnection);
    }
}

// KWin's focus chain is not exported to plugins: for the next in it, the effect has KWin choose as without mouse
// precedence.
void FadeBackEffect::activatePastShell()
{
    if (workspace()->activeWindow() || !options->isNextFocusPrefersMouse()) {
        return;
    }
    Window *under = windowUnderPointer();
    if (under && workspace()->requestFocus(under)) {
        return;
    }
    options->setNextFocusPrefersMouse(false);
    workspace()->activateNextWindow(nullptr);
    options->setNextFocusPrefersMouse(true);
}

// As Workspace::windowUnderMouse finds it, through the shell's surfaces.
Window *FadeBackEffect::windowUnderPointer() const
{
    const QList<Window *> &order = workspace()->stackingOrder();
    for (auto it = order.crbegin(); it != order.crend(); ++it) {
        Window *window = *it;
        const bool ofShell = window->surface() && window->surface()->client() == m_shell;
        const bool shown = window->isClient() && window->isShown() && window->isOnCurrentDesktop() && window->isOnCurrentActivity();
        if (!ofShell && shown && window->frameGeometry().contains(effects->cursorPos())) {
            return window;
        }
    }
    return nullptr;
}

// fadingpopups, glide, fade and scale animate no window another effect holds, and drop an animation they have begun
// once another takes it. Held as it comes, the popup needs no finding as it closes.
void FadeBackEffect::holdShellPopup(EffectWindow *w)
{
    const SurfaceInterface *surface = w->window()->surface();
    if (!w->isPopupWindow() || !m_shell || !surface || surface->client() != m_shell) {
        return;
    }
    for (const DataRole role : {WindowAddedGrabRole, WindowClosedGrabRole}) {
        w->setData(role, QVariant::fromValue(static_cast<void *>(this)));
    }
}

// Timed as the windows are, from the frame it starts to fade in; every screen's splash fades alike.
void FadeBackEffect::fadeSplash(std::chrono::nanoseconds presentation)
{
    if (!fading()) {
        return;
    }
    if (!m_splash.closedAt) {
        m_splash.closedAt = presentation;
    }
    const double elapsed = std::chrono::duration<double, std::milli>(presentation - *m_splash.closedAt).count();
    m_splash.opacity = rule("splashOpacity", elapsed);
}

bool FadeBackEffect::fading() const
{
    return !m_splash.windows.isEmpty();
}

// The bottom edge is the Start's way in only while the Start is gone, so a finger at the bottom of the open Start
// reaches the Start, and the right edge the side panel's only while the panel is away; a finger swiping keeps its edge
// until it lets go. An edge alone sets nothing in motion.
void FadeBackEffect::holdEdges()
{
    hold(m_bottomEdge, !m_start.active(), &FadeBackEffect::fingerMoved);
    hold(m_rightEdge, !m_panelShown, &FadeBackEffect::edgeFingerMoved);
}

void FadeBackEffect::hold(TouchEdge &edge, bool wanted, void (FadeBackEffect::*moved)(double))
{
    wanted = wanted || edge.fingerDown;
    if (wanted == edge.held) {
        return;
    }
    edge.held = wanted;
    if (!wanted) {
        effects->unregisterTouchBorder(edge.border, &edge.letGo);
        return;
    }
    // KWin holds that edge of every screen with nothing beyond it; only the primary screen's is the shell's way in.
    effects->registerRealtimeTouchBorder(edge.border, &edge.letGo, [this, &edge, moved](ElectricBorder, const QPointF &delta, LogicalOutput *output) {
        if (output != primaryScreen()) {
            return;
        }
        edge.fingerDown = true;
        Q_EMIT(this->*moved)(edge.border == ElectricBottom ? -delta.y() : -delta.x());
    });
}

// KWin may still be handing the release along the edge, so it is freed only on the event loop's next turn. The shell
// may answer nothing, the Start having opened all the way while the finger held.
void FadeBackEffect::takeEdge(TouchEdge &edge, void (FadeBackEffect::*letGo)())
{
    connect(&edge.letGo, &QAction::triggered, this, [this, &edge, letGo] {
        if (!std::exchange(edge.fingerDown, false)) {
            return;
        }
        Q_EMIT(this->*letGo)();
        QMetaObject::invokeMethod(this, &FadeBackEffect::holdEdges, Qt::QueuedConnection);
    });
}

// Holding the swipe sets nothing in motion; only the shell, answering, does.
void FadeBackEffect::takeSwipe(SwipeDirection direction, TouchpadSwipe &swipe, void (FadeBackEffect::*moved)(double),
                               void (FadeBackEffect::*letGo)())
{
    effects->registerTouchpadSwipeShortcut(direction, 3, &swipe.letGo, [this, &swipe, moved](qreal progress) {
        swipe.moving = true;
        Q_EMIT(this->*moved)(progress);
    });
    connect(&swipe.letGo, &QAction::triggered, this, [this, &swipe, letGo] {
        if (std::exchange(swipe.moving, false)) {
            Q_EMIT(this->*letGo)();
        }
    });
}

void FadeBackEffect::prePaintScreen(ScreenPrePaintData &data)
{
    const auto presentation = data.screen->backendOutput()->renderLoop()->nextPresentationTimestamp();
    m_seeThrough.advance(presentation);
    m_seeThrough.beginScreen(windowsYield(), [this](EffectWindow *w) {
        return stepsBack(w) ? w->screen() : nullptr;
    });
    if (data.screen == primaryScreen()) {
        if (moving()) {
            advance(m_start, presentation);
            advance(m_leave, presentation);
            step();
        }
        fadeSplash(presentation);
    }
    effects->prePaintScreen(data);
}

void FadeBackEffect::postPaintScreen()
{
    if (fading() && m_splash.opacity <= 0) {
        m_splash.windows.clear();
    }
    if (moving() || fading()) {
        effects->addRepaintFull();
    }
    m_seeThrough.repaintMoving();
    effects->postPaintScreen();
}

void FadeBackEffect::prePaintWindow(RenderView *view, EffectWindow *w, WindowPrePaintData &data)
{
    if (stepsBack(w)) {
        data.setTransformed();
    }
    if (m_splash.windows.contains(w)) {
        data.setTranslucent();
    }
    m_seeThrough.prePaint(w, data);
    effects->prePaintWindow(view, w, data);
}

bool FadeBackEffect::paintWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w,
                                 int mask, const Region &deviceRegion, WindowPaintData &data)
{
    stepBack(w, data);
    if (m_splash.windows.contains(w)) {
        data.multiplyOpacity(m_splash.opacity);
    }
    m_seeThrough.paint(w, data);
    return effects->paintWindow(renderTarget, viewport, w, mask, deviceRegion, data);
}

// KWin scales a window about its top left corner; the shift moves that to its screen's centre.
void FadeBackEffect::stepBack(EffectWindow *w, WindowPaintData &data) const
{
    if (!stepsBack(w)) {
        return;
    }
    const Look &look = w->screen() == primaryScreen() ? m_onPrimary : m_elsewhere;
    const QPointF centre = w->screen()->geometryF().center();
    data *= QVector2D(look.scale, look.scale);
    data += (centre - w->pos()) * (1 - look.scale);
    data.multiplyBrightness(look.brightness);
}

bool FadeBackEffect::paintScreen(const RenderTarget &renderTarget, const RenderViewport &viewport, int mask,
                                 const Region &deviceRegion, LogicalOutput *screen)
{
    const auto stepped = [this](EffectWindow *w, WindowPaintData &data) {
        stepBack(w, data);
    };
    const Region region = m_seeThrough.withWholeBlurs(screen, viewport, deviceRegion, stepped);
    return effects->paintScreen(renderTarget, viewport, mask, region, screen);
}

// The blur follows a window stepping back and one gliding with rekta-reflow; another effect that moves or deforms a
// window takes it where the blur would not follow.
bool FadeBackEffect::drawWindow(const RenderTarget &renderTarget, const RenderViewport &viewport, EffectWindow *w,
                                int mask, const Region &deviceRegion, WindowPaintData &data)
{
    const bool transformedByOthers = (mask & PAINT_WINDOW_TRANSFORMED) && !stepsBack(w) && !SeeThrough::glides(w);
    if (!transformedByOthers) {
        m_seeThrough.blurBehind(renderTarget, viewport, w, data, deviceRegion);
    }
    return effects->drawWindow(renderTarget, viewport, w, mask, deviceRegion, data);
}

bool FadeBackEffect::isActive() const
{
    return windowsYield() || m_seeThrough.active();
}

// A see-through window keeps itself off planes and scanout, so at rest a full-screen game keeps its scanout.
bool FadeBackEffect::blocksDirectScanout() const
{
    return windowsYield();
}

KWIN_EFFECT_FACTORY(FadeBackEffect, "metadata.json")

} // namespace KWin

#include "fadeback.moc"
