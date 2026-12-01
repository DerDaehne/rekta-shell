#include "appentries.h"

#include <QFile>
#include <QFuture>
#include <QPromise>
#include <QThreadPool>

#include <algorithm>
#include <cstring>
#include <memory>
#include <sys/inotify.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{

// A package install writes many files within a moment; they are read once it has settled for this long.
constexpr int settleMilliseconds = 100;

// Links and missing directories count only as entries come and go; a directory's content also when a file is written.
constexpr uint32_t linkMask = IN_CREATE | IN_DELETE | IN_MOVED_FROM | IN_MOVED_TO | IN_DELETE_SELF | IN_MOVE_SELF | IN_ONLYDIR | IN_DONT_FOLLOW;
constexpr uint32_t contentMask = linkMask | IN_CLOSE_WRITE;

QStringList xdgApplicationDirs()
{
    QString home = qEnvironmentVariable("XDG_DATA_HOME");
    if (home.isEmpty() && qEnvironmentVariableIsSet("HOME"))
        home = qEnvironmentVariable("HOME") + u"/.local/share"_s;
    QString system = qEnvironmentVariable("XDG_DATA_DIRS");
    if (system.isEmpty())
        system = u"/usr/local/share:/usr/share"_s;
    QStringList dirs;
    if (!home.isEmpty())
        dirs.append(home + u"/applications"_s);
    for (const QString &dir : system.split(u':', Qt::SkipEmptyParts))
        dirs.append(dir + u"/applications"_s);
    return dirs;
}

}

AppEntries::AppEntries(QObject *parent)
    : QObject(parent)
    , m_dirs(xdgApplicationDirs())
    , m_locale(DesktopFile::Locale::system())
    , m_inotify(inotify_init1(IN_NONBLOCK | IN_CLOEXEC))
{
    m_settle.setSingleShot(true);
    m_settle.setInterval(settleMilliseconds);
    connect(&m_settle, &QTimer::timeout, this, &AppEntries::scan);
    if (m_inotify >= 0) {
        m_events.setSocket(m_inotify);
        m_events.setEnabled(true);
        connect(&m_events, &QSocketNotifier::activated, this, &AppEntries::readEvents);
    } else {
        qWarning("AppEntries: no inotify, so the apps are read once and not again: %s", strerror(errno));
    }
    scan();
}

AppEntries::~AppEntries()
{
    m_events.setEnabled(false);
    if (m_inotify >= 0)
        ::close(m_inotify);
}

void AppEntries::setDirs(const QStringList &dirs)
{
    if (dirs == m_dirs)
        return;
    m_dirs = dirs;
    emit dirsChanged();
    scan();
}

QVariant AppEntries::byId(const QString &id) const
{
    auto entry = m_entries.constFind(id);
    if (entry == m_entries.constEnd() && m_lowercase.contains(id.toLower()))
        entry = m_entries.constFind(m_lowercase.value(id.toLower()));
    return id.isEmpty() || entry == m_entries.constEnd() ? QVariant::fromValue(nullptr) : QVariant(Scan::record(*entry));
}

QVariant AppEntries::byWindowClass(const QString &windowClass) const
{
    if (windowClass.isEmpty())
        return QVariant::fromValue(nullptr);
    for (const Qt::CaseSensitivity sensitivity : {Qt::CaseSensitive, Qt::CaseInsensitive}) {
        const auto found = std::find_if(m_entries.cbegin(), m_entries.cend(), [&](const Scan::Listed &listed) {
            return listed.entry.startupClass.compare(windowClass, sensitivity) == 0;
        });
        if (found != m_entries.cend())
            return Scan::record(*found);
    }
    return QVariant::fromValue(nullptr);
}

// One read at a time; a change while one runs is read by exactly one more.
void AppEntries::scan()
{
    if (m_scanning) {
        m_again = true;
        return;
    }
    m_scanning = true;
    m_again = false;
    const Scan::Input input{m_dirs, m_locale, m_cache, m_entries, m_scans};
    auto promise = std::make_shared<QPromise<Scan::Result>>();
    // Attached before the read starts: on a future already finished Qt calls the continuation at once, inside setDirs().
    promise->future().then(this, [this](const Scan::Result &result) {
        apply(result);
    });
    QThreadPool::globalInstance()->start([promise, input] {
        promise->start();
        promise->addResult(Scan::run(input));
        promise->finish();
    });
}

// A read for directories set anew meanwhile is dropped. One that put up a watch is followed by one more, which sees what
// changed before the watch stood.
void AppEntries::apply(const Scan::Result &result)
{
    m_scanning = false;
    if (result.dirs != m_dirs) {
        scan();
        return;
    }
    m_cache = result.cache;
    const bool watchedAnew = watch(result.watches);
    ++m_scans;
    emit scanned();
    if (result.dirs != m_dirs) // a handler set them anew: its own read is under way
        return;
    if (result.changed || !m_ready) {
        m_entries = result.entries;
        m_lowercase = result.lowercase;
        m_records = result.records;
        m_ready = true;
        emit entriesChanged();
    }
    if (m_again || watchedAnew)
        scan();
}

// Puts up the watches a read asks for and takes down the others; true when one is new or counts other names.
bool AppEntries::watch(const QHash<QString, Scan::Watch> &wanted)
{
    for (auto watched = m_watched.begin(); watched != m_watched.end();) {
        if (wanted.contains(watched.key())) {
            ++watched;
            continue;
        }
        inotify_rm_watch(m_inotify, watched->descriptor);
        m_watchedDirs.remove(watched->descriptor);
        watched = m_watched.erase(watched);
    }
    bool anew = false;
    for (auto want = wanted.constBegin(); want != wanted.constEnd(); ++want) {
        const auto watched = m_watched.constFind(want.key());
        if (watched != m_watched.constEnd() && watched->watch == want.value())
            continue;
        // A directory gone meanwhile has its parent's watch report it.
        const int descriptor = inotify_add_watch(m_inotify, QFile::encodeName(want.key()).constData(), want->content ? contentMask : linkMask);
        if (descriptor < 0)
            continue;
        m_watched.insert(want.key(), {descriptor, want.value()});
        m_watchedDirs.insert(descriptor, want.key());
        anew = true;
    }
    return anew;
}

void AppEntries::readEvents()
{
    alignas(inotify_event) char buffer[4096];
    bool relevant = false;
    for (ssize_t length; (length = ::read(m_inotify, buffer, sizeof buffer)) > 0;) {
        for (const char *at = buffer; at < buffer + length;) {
            const auto *event = reinterpret_cast<const inotify_event *>(at);
            relevant = take(*event) || relevant;
            at += sizeof(inotify_event) + event->len;
        }
    }
    if (relevant)
        m_settle.start();
}

// Whether an event counts (counts()), forgetting the watch the kernel took down with its directory; the read that
// follows puts up a new one if the directory is back.
bool AppEntries::take(const inotify_event &event)
{
    const bool relevant = counts(event);
    if (event.mask & IN_IGNORED)
        m_watched.remove(m_watchedDirs.take(event.wd));
    return relevant;
}

// Whether an event may change the entries. A watch already taken down reports nothing that counts.
bool AppEntries::counts(const inotify_event &event) const
{
    if (event.mask & IN_Q_OVERFLOW)
        return true;
    const auto dir = m_watchedDirs.constFind(event.wd);
    if (dir == m_watchedDirs.constEnd())
        return false;
    if (event.mask & (IN_DELETE_SELF | IN_MOVE_SELF))
        return true;
    const Scan::Watch &watch = m_watched.value(*dir).watch;
    const QString name = event.len > 0 ? QFile::decodeName(event.name) : QString();
    return (watch.content && ((event.mask & IN_ISDIR) || name.endsWith(u".desktop"))) || watch.names.contains(name);
}
