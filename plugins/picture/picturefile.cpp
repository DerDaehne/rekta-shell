#include "picturefile.h"

#include "groundimages.h"

#include <QFileInfo>
#include <QFuture>
#include <QImageReader>
#include <QPromise>
#include <QQmlEngine>
#include <QThreadPool>

#include <memory>

namespace
{

PictureFile::Header readHeader(const QString &path)
{
    if (!QFileInfo::exists(path))
        return {PictureFile::Missing, {}, false};
    QImageReader reader(path);
    const QSize size = reader.size();
    // A header that names no pixels (an SVG of width 0.4, say) can never be shown, so it is no picture.
    if (size.isEmpty())
        return {PictureFile::Unreadable, {}, false};
    return {PictureFile::Ready, size, bool(reader.transformation() & QImageIOHandler::TransformationRotate90)};
}

}

PictureFile::PictureFile(QObject *parent)
    : QObject(parent)
{
}

QUrl PictureFile::url() const
{
    if (m_path.isEmpty())
        return QUrl();
    return GroundImages::of(qmlEngine(this))->urlOf(m_path);
}

void PictureFile::setPath(const QString &path)
{
    if (path == m_path)
        return;
    m_path = path;
    const int number = ++m_reads;
    emit pathChanged();
    if (path.isEmpty()) {
        apply({});
        return;
    }
    apply({Reading, {}, false});
    auto promise = std::make_shared<QPromise<Header>>();
    // Attached before the read starts: on a future already finished Qt calls the continuation at once.
    promise->future().then(this, [this, number](const Header &header) {
        if (number == m_reads)
            apply(header);
    });
    QThreadPool::globalInstance()->start([promise, path] {
        promise->start();
        promise->addResult(readHeader(path));
        promise->finish();
    });
}

void PictureFile::apply(const Header &header)
{
    m_header = header;
    emit read();
}
