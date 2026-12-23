#pragma once

#include <QAnimationDriver>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

class QQuickWindow;

// Drives every animation of the program by the frames of the windows it moves, each at the pace of the screen it is on.
//
// Qt Quick's threaded render loop drives animations by one timer as soon as two windows show, at the rate the primary
// screen had when the program started: other screens, and a rate changed since, are never followed. Here the frame of a
// window moves the animations on, by the time that has passed. What they change asks for that window's next frame, which
// the compositor grants at the screen's own pace. A window they do not change draws nothing.
class FramePace : public QAnimationDriver
{
    Q_OBJECT

public:
    explicit FramePace(QObject *parent = nullptr);

    void advance() override;

protected:
    void start() override;
    void stop() override;

private:
    void follow(QQuickWindow *window);
    void followAll();
    void frameBegun();

    // Moves them on while no window draws: before the first frame, during a delay, or with every window covered.
    QTimer m_withoutFrames;
    bool m_due = false;
};

// Put once into a program's root, this has FramePace drive its animations from then on.
class PaceByFrames : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit PaceByFrames(QObject *parent = nullptr);
};
