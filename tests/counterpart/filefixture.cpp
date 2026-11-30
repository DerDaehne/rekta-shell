#include "filefixture.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>

#include <cstdio>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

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
