#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

// The folder a session keeps its notifications in, so that they outlive a restart of the shell: one text file and the
// pictures the notifications brought as pixels. Only the user may read it.
class NoticeFolder : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Made with the first thing written into it; without a path nothing is kept.
    Q_PROPERTY(QString path MEMBER m_path FINAL)

public:
    using QObject::QObject;

    // Empty when nothing was kept.
    Q_INVOKABLE QString read() const;
    Q_INVOKABLE bool write(const QString &text) const;
    // Adds to what was written; nothing where nothing was.
    Q_INVOKABLE void append(const QString &text) const;
    // Keeps the picture of an image-data hint (width, height, bytes a row, alpha, bits a sample, channels, bytes), made
    // small, and answers its path, or "" when the hint does not hold what it says or is larger than any picture here, or
    // when the pictures already kept leave no room.
    Q_INVOKABLE QString keepPicture(const QVariantList &imageData) const;
    // Removes every kept picture whose path or URL is not among these.
    Q_INVOKABLE void keepOnly(const QStringList &pictures) const;

private:
    bool make() const;
    qint64 pictureBytes() const;

    QString m_path;
};
