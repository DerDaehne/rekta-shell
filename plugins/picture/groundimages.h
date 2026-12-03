#pragma once

#include <QHash>
#include <QMutex>
#include <QQuickImageProvider>

class QQmlEngine;

// Reads the person's own picture for an Image as `image://ground/<number>`. The number stands for the path, so Qt's own
// log lines about a picture it cannot decode name the number and never the person's path. Read off the GUI thread,
// scaled while it decodes and turned by its orientation, so the Image sees it upright.
class GroundImages : public QQuickImageProvider
{
public:
    GroundImages();

    // The provider of `engine`, added on first use.
    static GroundImages *of(QQmlEngine *engine);

    // The URL of the image that reads `path`; the same one for the same path.
    QUrl urlOf(const QString &path);

    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    QString pathOf(int number);

    QMutex m_lock;
    QHash<QString, int> m_numbers;
    QHash<int, QString> m_paths;
};
