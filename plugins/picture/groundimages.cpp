#include "groundimages.h"

#include <QImageReader>
#include <QMutexLocker>
#include <QQmlEngine>

using namespace Qt::StringLiterals;

namespace
{
const QString provider = u"ground"_s;
}

GroundImages::GroundImages()
    : QQuickImageProvider(Image, ForceAsynchronousImageLoading)
{
}

GroundImages *GroundImages::of(QQmlEngine *engine)
{
    if (auto *added = dynamic_cast<GroundImages *>(engine->imageProvider(provider)))
        return added;
    auto *created = new GroundImages;
    engine->addImageProvider(provider, created);
    return created;
}

QUrl GroundImages::urlOf(const QString &path)
{
    const QMutexLocker locker(&m_lock);
    int number = m_numbers.value(path, 0);
    if (number == 0) {
        number = m_numbers.size() + 1;
        m_numbers.insert(path, number);
        m_paths.insert(number, path);
    }
    return QUrl(u"image://%1/%2"_s.arg(provider).arg(number));
}

QString GroundImages::pathOf(int number)
{
    const QMutexLocker locker(&m_lock);
    return m_paths.value(number);
}

QImage GroundImages::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    const QString path = pathOf(id.toInt());
    QImageReader reader(path);
    reader.setAutoTransform(true);
    if (requestedSize.isValid())
        reader.setScaledSize(requestedSize);
    QImage image;
    if (!reader.read(&image))
        return {};
    *size = image.size();
    return image;
}
