#include "filefixture.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QPainter>

#include <cstdio>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

FileFixture::FileFixture(QObject *parent)
    : QObject(parent)
{
}

QString FileFixture::path(const QString &relative) const
{
    return m_root.filePath(relative);
}

bool FileFixture::write(const QString &relative, const QString &text)
{
    const QString file = path(relative);
    QDir().mkpath(QFileInfo(file).path());
    QFile out(file);
    return out.open(QFile::WriteOnly | QFile::Truncate) && out.write(text.toUtf8()) >= 0;
}

bool FileFixture::makeDir(const QString &relative)
{
    return QDir().mkpath(path(relative));
}

bool FileFixture::link(const QString &target, const QString &relative)
{
    const QString at = path(relative);
    QDir().mkpath(QFileInfo(at).path());
    return ::symlink(QFile::encodeName(target).constData(), QFile::encodeName(at).constData()) == 0;
}

bool FileFixture::move(const QString &from, const QString &to)
{
    return ::rename(QFile::encodeName(path(from)).constData(), QFile::encodeName(path(to)).constData()) == 0;
}

bool FileFixture::setModified(const QString &relative, qint64 seconds)
{
    const timespec times[2] = {{seconds, 0}, {seconds, 0}};
    return ::utimensat(AT_FDCWD, QFile::encodeName(path(relative)).constData(), times, 0) == 0;
}

bool FileFixture::remove(const QString &relative)
{
    const QFileInfo info(path(relative));
    if (info.isDir() && !info.isSymLink())
        return QDir(info.filePath()).removeRecursively();
    return QFile::remove(info.filePath());
}

bool FileFixture::writePicture(const QString &relative, int width, int height, const QColor &fill, const QVariantList &marks)
{
    QImage picture(width, height, QImage::Format_ARGB32);
    picture.fill(fill);
    QPainter painter(&picture);
    painter.setCompositionMode(QPainter::CompositionMode_Source);
    for (const QVariant &mark : marks) {
        const QVariantMap at = mark.toMap();
        painter.fillRect(at[u"x"_s].toInt(), at[u"y"_s].toInt(), at[u"width"_s].toInt(), at[u"height"_s].toInt(), at[u"color"_s].value<QColor>());
    }
    painter.end();
    const QString file = path(relative);
    QDir().mkpath(QFileInfo(file).path());
    return picture.save(file);
}

QStringList FileFixture::names(const QString &relative) const
{
    return QDir(path(relative)).entryList(QDir::AllEntries | QDir::NoDotAndDotDot);
}

QString FileFixture::mode(const QString &relative) const
{
    // The hex digits of Qt's flags: owner, user, group, others.
    const int permissions = QFile::permissions(path(relative)).toInt();
    return u"%1%2%3"_s.arg(permissions >> 12 & 7).arg(permissions >> 4 & 7).arg(permissions & 7);
}

QString FileFixture::text(const QUrl &file) const
{
    QFile in(file.toLocalFile());
    return in.open(QFile::ReadOnly) ? QString::fromUtf8(in.readAll()) : QString();
}

int FileFixture::setAllocationLimit(int megabytes)
{
    const int before = QImageReader::allocationLimit();
    QImageReader::setAllocationLimit(megabytes);
    return before;
}
