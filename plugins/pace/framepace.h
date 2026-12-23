#pragma once

#include <QAnimationDriver>
#include <QElapsedTimer>
#include <QHash>
#include <QSet>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

class QQuickWindow;
class QScreen;

// Drives every animation of the program by the frames of the windows it moves, each at the pace of the screen it is on.
//
// Qt Quick's threaded render loop drives animations by one timer as soon as two windows show, at the rate the primary
// screen had when the program started, cut to whole milliseconds: other screens, and a rate changed since, are never
// followed, and even the primary one gets a doubled step whenever the timer has slipped a frame. Here the animations move
// on right before a window draws, to the time of its screen's beat; the window then asks for its next frame, which the
// compositor grants at the screen's own pace. A window they do not change draws nothing.
class FramePace : public QAnimationDriver
{
    Q_OBJECT

public:
    explicit FramePace(QObject *parent = nullptr);

    void advance() override;
    qint64 elapsed() const override;
    bool eventFilter(QObject *watched, QEvent *event) override;

protected:
    void start() override;
    void stop() override;

private:
    // The frames of a screen as an even beat, in nanoseconds since the start.
    struct Beat {
        double time = 0;
        double interval = 0;
        QSet<const QQuickWindow *> drawn;
    };

    void followAll();
    void stepTo(double time);
    double beatOf(const QQuickWindow *window);

    QElapsedTimer m_clock;
    double m_now = 0;
    QHash<const QScreen *, Beat> m_beats;
    // Moves them on while no window draws: before the first frame, during a delay, or with every window covered.
    QTimer m_withoutFrames;
};

// Put once into a program's root, this has FramePace drive its animations from then on.
class PaceByFrames : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit PaceByFrames(QObject *parent = nullptr);
};
