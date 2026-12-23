#include "framepace.h"

#include <QGuiApplication>
#include <QPointer>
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
    // A little longer than a frame of the slowest screen, so that it never comes between two frames.
    m_withoutFrames.start(std::chrono::ceil<std::chrono::milliseconds>(slowestFrame() * 5 / 4));
    QAnimationDriver::start();
    followAll();
}

void FramePace::stop()
{
    m_withoutFrames.stop();
    QAnimationDriver::stop();
}

void FramePace::advance()
{
    stepTo(m_clock.nsecsElapsed());
}

void FramePace::stepTo(double time)
{
    if (!isRunning()) {
        return;
    }
    m_withoutFrames.start();
    // A window that came since shows in one of the next frames.
    followAll();
    m_now = std::max(m_now, time);
    advanceAnimation();
}

void FramePace::followAll()
{
    const auto windows = QGuiApplication::allWindows();
    for (QWindow *window : windows) {
        if (qobject_cast<QQuickWindow *>(window) && !window->property("followsPace").toBool()) {
            window->setProperty("followsPace", true);
            window->installEventFilter(this);
        }
    }
}

bool FramePace::eventFilter(QObject *watched, QEvent *event)
{
    if (event->type() != QEvent::UpdateRequest || !isRunning()) {
        return false;
    }
    auto *window = static_cast<QQuickWindow *>(watched);
    stepTo(beatOf(window));
    // Drawing clears what the step has changed, so the next frame is asked for once this one is on its way.
    if (isRunning() && QQuickWindowPrivate::get(window)->dirtyItemList) {
        QMetaObject::invokeMethod(window, &QWindow::requestUpdate, Qt::QueuedConnection);
    }
    return false;
}

// A frame begins a little early or late, as busy as the machine is, but shows at an even pace. So each one counts as one
// interval of its screen, and an eighth of what the clock says otherwise is made up for. The interval itself follows
// more slowly, for a screen whose rate varies. Only after a real pause does the beat start anew.
double FramePace::beatOf(const QQuickWindow *window)
{
    Beat &beat = m_beats[window->screen()];
    const double begun = m_clock.nsecsElapsed();
    const double late = begun - beat.time - beat.interval;
    if (beat.interval == 0 || late > 1.5 * beat.interval) {
        beat = {begun, 1e9 / rateOf(window->screen()), {window}};
    } else if (beat.drawn.contains(window)) {
        beat = {beat.time + beat.interval + late / 8, beat.interval + late / 256, {window}};
    } else {
        // Another window of the same frame.
        beat.drawn.insert(window);
    }
    return beat.time;
}

PaceByFrames::PaceByFrames(QObject *parent)
    : QObject(parent)
{
    // Kept as long as the program: a reload of the configuration creates this object anew before the old one goes.
    static QPointer<FramePace> pace;
    if (pace) {
        return;
    }
    pace = new FramePace(QCoreApplication::instance());
    // The threaded render loop alone brings one; without it Qt moves animations by a timer of 16 ms.
    if (QAnimationDriver *qtQuicks = QSGRenderLoop::instance()->animationDriver()) {
        qtQuicks->uninstall();
    }
    pace->install();
}
