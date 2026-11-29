#pragma once

#include "scan.h"

#include <QObject>
#include <QSocketNotifier>
#include <QTimer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

struct inotify_event;

// The desktop entries of the applications directories, for every place of the shell that lists, starts or names apps.
// It reads them off the GUI thread and reads a file again only when it changed; it watches only the applications
// directories and the links on their way (see Scan), and reports only a change of what they hold.
class AppEntries : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    // In order of precedence, the first one's entries taking the place of the others' under the same ID; the XDG data
    // directories' (XDG_DATA_HOME, then XDG_DATA_DIRS), as Quickshell has them, unless set.
    Q_PROPERTY(QStringList dirs READ dirs WRITE setDirs NOTIFY dirsChanged FINAL)
    // Every entry they hold, NoDisplay ones too, by desktop file ID, as Scan::record() has them.
    Q_PROPERTY(QVariantList entries READ entries NOTIFY entriesChanged FINAL)
    // Whether they have been read once. It changes along with the entries, so a binding that reads it before it looks one
    // up follows the entries as they change.
    Q_PROPERTY(bool ready READ ready NOTIFY entriesChanged FINAL)
    // How many times they have been read.
    Q_PROPERTY(int scans READ scans NOTIFY scanned FINAL)

public:
    explicit AppEntries(QObject *parent = nullptr);
    ~AppEntries() override;

    QStringList dirs() const
    {
        return m_dirs;
    }
    void setDirs(const QStringList &dirs);
    QVariantList entries() const
    {
        return m_records;
    }
    bool ready() const
    {
        return m_ready;
    }
    int scans() const
    {
        return m_scans;
    }

    // The entry of a desktop file ID, else of the one ID that differs from it in case alone; null for "" and for none.
    Q_INVOKABLE QVariant byId(const QString &id) const;
    // The entry whose StartupWMClass names this window class, else one whose differs in case alone, the first by ID where
    // several do; null for "" and for none.
    Q_INVOKABLE QVariant byWindowClass(const QString &windowClass) const;

signals:
    void dirsChanged();
    void entriesChanged();
    void scanned();

private:
    struct Watched {
        int descriptor;
        Scan::Watch watch;
    };

    void scan();
    void apply(const Scan::Result &result);
    bool watch(const QHash<QString, Scan::Watch> &wanted);
    void readEvents();
    bool take(const inotify_event &event);
    bool counts(const inotify_event &event) const;

    QStringList m_dirs;
    DesktopFile::Locale m_locale;
    QHash<QString, Scan::Cached> m_cache;
    QMap<QString, Scan::Listed> m_entries;
    QHash<QString, QString> m_lowercase;
    QVariantList m_records;
    bool m_ready = false;
    int m_scans = 0;
    bool m_scanning = false;
    bool m_again = false;
    QTimer m_settle;
    int m_inotify = -1;
    QSocketNotifier m_events{QSocketNotifier::Read};
    // By directory, and the directory of each descriptor.
    QHash<QString, Watched> m_watched;
    QHash<int, QString> m_watchedDirs;
};
