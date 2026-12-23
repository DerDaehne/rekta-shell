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

quint64 FramePace::advanceFor(const QQuickWindow *window)
{
    stepTo(beatOf(window));
    return m_steps;
}

void FramePace::stepTo(double time)
{
    if (!isRunning()) {
        return;
    }
    // A little longer than a frame of the slowest screen, so that it never comes between two frames.
    m_withoutFrames.start(std::chrono::ceil<std::chrono::milliseconds>(slowestFrame() * 5 / 4));
    // A window that came since shows in one of the next frames.
    followAll();
    if (time > m_now) {
        m_now = time;
        ++m_steps;
    }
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

// A frame begins a little early or late, as busy as the machine is, but shows at an even pace. So each one counts as one
// interval of its screen, and an eighth of what the clock says otherwise is made up for. The interval itself follows
// more slowly, for a screen whose rate varies. Only after a real pause, or once the screen has another rate, does the
// beat start anew: from the second frame on, as the first one begins at once and only the next waits for the screen.
double FramePace::beatOf(const QQuickWindow *window)
{
    Beat &beat = m_beats[window->screen()];
    const double begun = m_clock.nsecsElapsed();
    const double late = begun - beat.time - beat.interval;
    const qreal rate = rateOf(window->screen());
    if (beat.rate != rate || late > 1.5 * beat.interval) {
        beat = {begun, 1e9 / rate, rate, {window}, false};
    } else if (!beat.drawn.contains(window) && late < -beat.interval / 2) {
        // Another window of the same frame.
        beat.drawn.insert(window);
    } else if (!beat.onScreen) {
        beat = {begun, beat.interval, rate, {window}, true};
    } else {
        beat = {beat.time + beat.interval + late / 8, beat.interval + late / 256, rate, {window}, true};
    }
    return beat.time;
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
    const quint64 step = m_pace->advanceFor(m_window);
    // No step since the last frame, because another screen's frame was ahead, says nothing about this window.
    if (step != m_step) {
        m_step = step;
        m_moves = QQuickWindowPrivate::get(m_window)->dirtyItemList;
    }
    // Drawing clears what the step has changed, so the next frame is asked for once this one is on its way.
    m_nextWanted = m_moves && m_pace->isRunning();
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
