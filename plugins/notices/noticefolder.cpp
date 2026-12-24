#include "noticefolder.h"

#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QSaveFile>
#include <QTemporaryFile>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{

constexpr auto ownerOnly = QFile::ReadOwner | QFile::WriteOwner;
// Enough for the 20 px field a notification's picture stands in, on any screen.
constexpr int keptSide = 128;
constexpr int longestSide = 4096;

// The pixels as an image that still reads them from `pixels`, or a null one when the figures do not fit them.
QImage imageOf(const QVariantList &imageData, const QByteArray &pixels)
{
    const int width = imageData[0].toInt();
    const int height = imageData[1].toInt();
    const qint64 rowBytes = imageData[2].toInt();
    const bool alpha = imageData[3].toBool();
    const int channels = alpha ? 4 : 3;
    if (width < 1 || height < 1 || width > longestSide || height > longestSide)
        return {};
    if (imageData[4].toInt() != 8 || imageData[5].toInt() != channels)
        return {};
    // The last row may end with its last pixel.
    if (rowBytes < width * channels || pixels.size() < rowBytes * (height - 1) + width * channels)
        return {};
    return QImage(reinterpret_cast<const uchar *>(pixels.constData()), width, height, rowBytes,
                  alpha ? QImage::Format_RGBA8888 : QImage::Format_RGB888);
}

// Down to keptSide on its shorter side; a large one first goes the quick way to twice that.
QImage shrunk(const QImage &image)
{
    const QSize kept = image.size().scaled(keptSide, keptSide, Qt::KeepAspectRatioByExpanding);
    if (kept.width() >= image.width())
        return image;
    const QImage closer = image.width() > 2 * kept.width() ? image.scaled(2 * kept) : image;
    return closer.scaled(kept, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
}

}

bool NoticeFolder::make() const
{
    return !m_path.isEmpty() && QDir().mkpath(m_path) && QFile::setPermissions(m_path, ownerOnly | QFile::ExeOwner);
}

QString NoticeFolder::read() const
{
    QFile file(m_path + u"/notices.json"_s);
    return !m_path.isEmpty() && file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()) : QString();
}

bool NoticeFolder::write(const QString &text) const
{
    if (!make())
        return false;
    QSaveFile file(m_path + u"/notices.json"_s);
    const bool written = file.open(QIODevice::WriteOnly) && file.setPermissions(ownerOnly) && file.write(text.toUtf8()) != -1 && file.commit();
    if (!written)
        qWarning().noquote() << "NoticeFolder: cannot keep the notifications:" << file.errorString();
    return written;
}

QString NoticeFolder::keepPicture(const QVariantList &imageData) const
{
    if (imageData.size() != 7)
        return {};
    const QByteArray pixels = imageData[6].toByteArray();
    const QImage image = imageOf(imageData, pixels);
    if (image.isNull() || !make())
        return {};
    // A name of its own for each, as a view keeps showing the picture it read under a name before. Only the user may read it.
    QTemporaryFile file(m_path + u"/XXXXXX.png"_s);
    if (!file.open() || !shrunk(image).save(&file, "PNG"))
        return {};
    file.setAutoRemove(false);
    return file.fileName();
}

void NoticeFolder::keepOnly(const QStringList &pictures) const
{
    if (m_path.isEmpty())
        return;
    QStringList names;
    std::transform(pictures.cbegin(), pictures.cend(), std::back_inserter(names), [](const QString &picture) {
        return QFileInfo(picture).fileName();
    });
    QDir folder(m_path);
    for (const QString &name : folder.entryList({u"*.png"_s}, QDir::Files)) {
        if (!names.contains(name))
            folder.remove(name);
    }
}
