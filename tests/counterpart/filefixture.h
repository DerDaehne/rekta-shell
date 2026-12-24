#pragma once

#include <QColor>
#include <QObject>
#include <QTemporaryDir>
#include <QUrl>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

// Files a test writes, links, moves and removes, all below a directory of its own that goes with the object. Each path
// is taken below that directory; each call answers whether it did what it says.
class FileFixture : public QObject
{
    Q_OBJECT
    QML_ELEMENT

public:
    explicit FileFixture(QObject *parent = nullptr);

    // The full path of `relative` below the fixture's directory.
    Q_INVOKABLE QString path(const QString &relative) const;
    // Writes the file over in place, as an editor that does not rename does; makes the directories on its way.
    Q_INVOKABLE bool write(const QString &relative, const QString &text);
    Q_INVOKABLE bool makeDir(const QString &relative);
    // A symbolic link at `relative` to `target`, which is taken as it is written: relative to the link's directory or
    // absolute.
    Q_INVOKABLE bool link(const QString &target, const QString &relative);
    // rename(2): what `to` named before is replaced in one step, as a NixOS rebuild swaps a profile's link.
    Q_INVOKABLE bool move(const QString &from, const QString &to);
    // Sets the file's access and modification time to `seconds` after the epoch; the Nix store gives every file 1.
    Q_INVOKABLE bool setModified(const QString &relative, qint64 seconds);
    // A file, a link or a whole directory.
    Q_INVOKABLE bool remove(const QString &relative);
    // A picture of `width` × `height` in `fill`, each of `marks` ({x, y, width, height, color}) put over it as it is,
    // alpha included, in the format its name ends in.
    Q_INVOKABLE bool writePicture(const QString &relative, int width, int height, const QColor &fill, const QVariantList &marks);
    // Qt's limit for one decoded image, in megabytes (0: none); answers the one before, to put back.
    Q_INVOKABLE int setAllocationLimit(int megabytes);
    // The names in a directory, in order, and the permissions of a file or directory in octal ("700").
    Q_INVOKABLE QStringList names(const QString &relative) const;
    Q_INVOKABLE QString mode(const QString &relative) const;
    // The text of a file the tests bring along, named by URL.
    Q_INVOKABLE QString text(const QUrl &file) const;

private:
    QTemporaryDir m_root;
};
