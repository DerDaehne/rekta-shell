#pragma once

#include <QObject>
#include <QSize>
#include <QUrl>
#include <QtQml/qqmlregistration.h>

// A picture's file as far as its header says: its size and whether its orientation turns it, read off the GUI thread
// and without its pixels. The ground takes them to read the picture only as large as it covers a screen and never
// larger than the file, which Qt alone does not when it crops.
class PictureFile : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // The file's local path; "" for none.
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged FINAL)
    // The picture as a URL for an Image, read at the size it asks for and upright; never names the path.
    Q_PROPERTY(QUrl url READ url NOTIFY pathChanged FINAL)
    Q_PROPERTY(Status status READ status NOTIFY read FINAL)
    // In pixels as stored, before its orientation turns it; invalid unless Ready.
    Q_PROPERTY(QSize size READ size NOTIFY read FINAL)
    // Its orientation turns it a quarter, so it shows as tall as it is stored wide.
    Q_PROPERTY(bool turned READ turned NOTIFY read FINAL)

public:
    // Null without a path; Missing where no file is; Unreadable where Qt finds no picture it can read in it.
    enum Status { Null, Reading, Ready, Missing, Unreadable };
    Q_ENUM(Status)

    struct Header {
        Status status = Null;
        QSize size;
        bool turned = false;
    };

    explicit PictureFile(QObject *parent = nullptr);

    QString path() const
    {
        return m_path;
    }
    void setPath(const QString &path);
    QUrl url() const;
    Status status() const
    {
        return m_header.status;
    }
    QSize size() const
    {
        return m_header.size;
    }
    bool turned() const
    {
        return m_header.turned;
    }

signals:
    void pathChanged();
    void read();

private:
    void apply(const Header &header);

    QString m_path;
    Header m_header;
    // Counts the paths set, so the header of a path set before is never taken for the current one's.
    int m_reads = 0;
};
