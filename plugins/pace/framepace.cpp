#include "framepace.h"

#include <QGuiApplication>
#include <QQuickWindow>
#include <QScreen>
#include <private/qquickwindow_p.h>
#include <private/qsgrenderloop_p.h>

using namespace std::chrono_literals;

namespace
{

// Some platforms report no rate or nonsense; Qt then takes 60 as well.
qreal rateOf(const QScreen *screen)
{
    return screen->refreshRate() < 1 ? 60 : screen->refreshRate();
}

std::chrono::nanoseconds slowestFrame()
{
    qreal rate = 0;
    for (const QScreen *screen : QGuiApplication::screens()) {
        rate = rate == 0 ? rateOf(screen) : std::min(rate, rateOf(screen));
    }
    return std::chrono::nanoseconds(1s) / (rate == 0 ? 60 : qRound(rate));
}

}

FramePace::FramePace(QObject *parent)
    : QAnimationDriver(parent)
{
    m_withoutFrames.setTimerType(Qt::PreciseTimer);
    // Each step starts it again, so it falls silent by itself once nothing moves any more.
    m_withoutFrames.setSingleShot(true);
    connect(&m_withoutFrames, &QTimer::timeout, this, &FramePace::advance);
}

qint64 FramePace::elapsed() const
{
    return qint64(m_now / 1e6);
}

void FramePace::start()
{
    m_clock.start();
    m_now = 0;
    m_beats.clear();
    // No window has a reason to draw before the first step.
    m_withoutFrames.start(1ms);
    QAnimationDriver::start();
    followAll();
}

void FramePace::advance()
{
    stepTo(m_clock.nsecsElapsed());
}

void FramePace::advanceFor(const QQuickWindow *window)
{
    const QScreen *screen = window->screen();
    stepTo(m_beats[screen].frame(window, m_clock.nsecsElapsed(), rateOf(screen)));
}

void FramePace::stepTo(double time)
{
    if (!isRunning()) {
        return;
    }
    // Animations count whole milliseconds, so less would move nothing and the window would ask for no further frame.
    if (qint64(time / 1e6) <= elapsed()) {
        if (!m_withoutFrames.isActive()) {
            m_withoutFrames.start(1ms);
        }
        return;
    }
    // A little longer than a frame of the slowest screen, so that it never comes between two frames.
    m_withoutFrames.start(std::chrono::ceil<std::chrono::milliseconds>(slowestFrame() * 5 / 4));
    // A window that came since shows in one of the next frames.
    followAll();
    m_now = time;
    advanceAnimation();
}

void FramePace::followAll()
{
    const auto windows = QGuiApplication::allWindows();
    for (QWindow *window : windows) {
        auto *quickWindow = qobject_cast<QQuickWindow *>(window);
        if (quickWindow && !window->property("followsPace").toBool()) {
            window->setProperty("followsPace", true);
            new WindowFrames(quickWindow, this);
        }
    }
}

WindowFrames::WindowFrames(QQuickWindow *window, FramePace *pace)
    : QObject(window)
    , m_window(window)
    , m_pace(pace)
{
    // The render thread begins a frame while the GUI thread waits for it, so the flag is up before anything asks again.
    connect(window, &QQuickWindow::beforeFrameBegin, this, [this] { m_drawing = true; }, Qt::DirectConnection);
    connect(window, &QQuickWindow::afterFrameEnd, this, [this] { m_drawing = false; }, Qt::DirectConnection);
    connect(window, &QQuickWindow::afterFrameEnd, this, &WindowFrames::askForNext, Qt::QueuedConnection);
    window->installEventFilter(this);
}

bool WindowFrames::eventFilter(QObject *, QEvent *event)
{
    if (event->type() != QEvent::UpdateRequest || !m_pace->isRunning()) {
        return false;
    }
    if (m_drawing) {
        m_nextWanted = true;
        return true;
    }
    m_pace->advanceFor(m_window);
    // Drawing clears what the step has changed, so the next frame is asked for once this one is on its way.
    m_nextWanted = m_pace->isRunning() && QQuickWindowPrivate::get(m_window)->dirtyItemList;
    // For a render loop that draws without telling when.
    QMetaObject::invokeMethod(this, &WindowFrames::askForNext, Qt::QueuedConnection);
    return false;
}

void WindowFrames::askForNext()
{
    if (m_nextWanted && !m_drawing) {
        m_nextWanted = false;
        m_window->requestUpdate();
    }
}

PaceByFrames::PaceByFrames(QObject *parent)
    : QObject(parent)
{
    // Never deleted: a reload of the configuration creates this object anew, and at the program's end Qt's own driver
    // would take over running animations with a timer that no event loop serves any more.
    static FramePace *pace = nullptr;
    if (pace) {
        return;
    }
    pace = new FramePace;
    // The threaded render loop alone brings one; without it Qt moves animations by a timer of 16 ms.
    if (QAnimationDriver *qtQuicks = QSGRenderLoop::instance()->animationDriver()) {
        qtQuicks->uninstall();
    }
    pace->install();
}
