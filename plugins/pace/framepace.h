#pragma once

#include <QAnimationDriver>
#include <QElapsedTimer>
#include <QHash>
#include <QSet>
#include <QTimer>
#include <QtQml/qqmlregistration.h>
#include <atomic>

class QQuickWindow;
class QScreen;

// Drives every animation of the program by the frames of the windows it moves, each at the pace of the screen it is on.
//
// Qt Quick's threaded render loop drives animations by one timer as soon as two windows show, at the rate the primary
// screen had when the program started, cut to whole milliseconds: other screens, and a rate changed since, are never
// followed, and even the primary one gets a doubled step whenever the timer has slipped a frame. Here the animations move
// on right before a window draws, to the time of its screen's beat; the window then asks for its next frame, which the
// compositor grants at the screen's own pace. A window they do not change draws nothing.
//
// This can go once Qt Quick itself moves the animations of several windows at the pace of each one's screen: while
// QSGThreadedRenderLoop::startOrStopAnimationTimer still starts a timer for more than one window, it is needed.
class FramePace : public QAnimationDriver
{
    Q_OBJECT

public:
    explicit FramePace(QObject *parent = nullptr);

    void advance() override;
    qint64 elapsed() const override;
    // Moves the animations on to the frame this window is about to draw. Returns how many steps they took so far.
    quint64 advanceFor(const QQuickWindow *window);

protected:
    void start() override;

private:
    // The frames of a screen as an even beat, in nanoseconds since the start.
    struct Beat {
        double time = 0;
        double interval = 0;
        qreal rate = 0;
        QSet<const QQuickWindow *> drawn;
        bool onScreen = false;
    };

    void followAll();
    void stepTo(double time);
    double beatOf(const QQuickWindow *window);

    QElapsedTimer m_clock;
    double m_now = 0;
    quint64 m_steps = 0;
    QHash<const QScreen *, Beat> m_beats;
    // Moves them on while no window draws: before the first frame, during a delay, or with every window covered.
    QTimer m_withoutFrames;
};

// Gives a window at most one frame per refresh of its screen.
//
// The compositor holds a window's next frame back only once it has the current one. A frame asked for while the render
// thread still draws, as a step of another window's frame does, would begin at once: two in one refresh, none in the next.
class WindowFrames : public QObject
{
    Q_OBJECT

public:
    WindowFrames(QQuickWindow *window, FramePace *pace);

    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void askForNext();

    QQuickWindow *m_window;
    FramePace *m_pace;
    // Written by the render thread.
    std::atomic_bool m_drawing = false;
    quint64 m_step = 0;
    bool m_moves = false;
    bool m_nextWanted = false;
};

// Put once into a program's root, this has FramePace drive its animations from then on.
class PaceByFrames : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit PaceByFrames(QObject *parent = nullptr);
};
