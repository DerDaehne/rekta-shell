#include "framepace.h"

#include <QGuiApplication>
#include <QPointer>
#include <QQuickWindow>
#include <QScreen>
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

void FramePace::start()
{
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
    m_due = false;
    if (!isRunning()) {
        return;
    }
    m_withoutFrames.start();
    // A window that came since shows in one of the next frames.
    followAll();
    advanceAnimation();
}

void FramePace::followAll()
{
    const auto windows = QGuiApplication::allWindows();
    for (QWindow *window : windows) {
        if (auto *quick = qobject_cast<QQuickWindow *>(window)) {
            follow(quick);
        }
    }
}

// The signal comes right before the window hands its scene over, too late to change it: the step waits until then.
void FramePace::follow(QQuickWindow *window)
{
    connect(window, &QQuickWindow::afterAnimating, this, &FramePace::frameBegun, Qt::UniqueConnection);
}

void FramePace::frameBegun()
{
    if (isRunning() && !m_due) {
        m_due = true;
        QMetaObject::invokeMethod(this, &FramePace::advance, Qt::QueuedConnection);
    }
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
