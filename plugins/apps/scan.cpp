#include "scan.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QLoggingCategory>

#include <sys/stat.h>

using namespace Qt::StringLiterals;

Q_LOGGING_CATEGORY(lcApps, "rekta.apps", QtInfoMsg)

namespace Scan
{

namespace
{

// Links of a path may chain through each other; a path that needs more than this many is taken as missing.
constexpr int mostLinkHops = 40;

struct Found {
    QString id;
    QString path;
};

QString joined(const QString &dir, const QString &name)
{
    return dir == u"/" ? u"/"_s + name : dir + u'/' + name;
}

// The directory `path` names with every link in it resolved, empty when it does not exist. On the way it asks to watch
// what would change that: the directory each link lies in, for the link's name (a NixOS rebuild swaps such links), and
// for a directory that is missing, the nearest one that exists, for the name that is missing.
QString resolve(const QString &path, QHash<QString, Watch> &watches)
{
    QStringList pending = path.split(u'/', Qt::SkipEmptyParts);
    QString resolved = u"/"_s;
    for (int hops = 0; !pending.isEmpty() && hops <= mostLinkHops;) {
        const QString name = pending.takeFirst();
        if (name == u"." || name == u"..") {
            resolved = name == u"." ? resolved : QFileInfo(resolved).path();
            continue;
        }
        const QFileInfo info(joined(resolved, name));
        if (!info.isSymLink() && !info.isDir()) {
            watches[resolved].names.insert(name);
            return {};
        }
        if (info.isSymLink()) {
            watches[resolved].names.insert(name);
            pending = info.symLinkTarget().split(u'/', Qt::SkipEmptyParts) + pending;
            resolved = u"/"_s;
            ++hops;
        } else {
            resolved = info.filePath();
        }
    }
    return pending.isEmpty() ? resolved : QString();
}

// Every desktop file below `dir` in the order Quickshell reads them: by name, case aside, a subdirectory's files in its
// place with the subdirectory's name and "-" before their IDs. Each directory read is watched for its content.
void list(const QString &dir, const QString &prefix, QSet<QString> &seen, QList<Found> &found, QHash<QString, Watch> &watches)
{
    const QString canonical = QFileInfo(dir).canonicalFilePath();
    // A link back up the tree would never end.
    if (canonical.isEmpty() || seen.contains(canonical))
        return;
    seen.insert(canonical);
    watches[canonical].content = true;
    for (const QFileInfo &info : QDir(dir).entryInfoList(QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot)) {
        if (info.isDir())
            list(info.filePath(), prefix + info.fileName() + u'-', seen, found, watches);
        else if (info.isFile() && info.fileName().endsWith(u".desktop"))
            found.append({prefix + info.completeBaseName(), info.filePath()});
    }
}

std::optional<Stamp> stampOf(const QString &path)
{
    struct stat status;
    if (::stat(QFile::encodeName(path).constData(), &status) != 0)
        return std::nullopt;
    const auto nanoseconds = [](const timespec &time) {
        return qint64(time.tv_sec) * 1'000'000'000 + time.tv_nsec;
    };
    return Stamp{status.st_dev, status.st_ino, status.st_size, nanoseconds(status.st_mtim), nanoseconds(status.st_ctim)};
}

std::optional<DesktopFile::Entry> parseFile(const QString &path, const DesktopFile::Locale &locale)
{
    QFile file(path);
    if (!file.open(QFile::ReadOnly))
        return std::nullopt;
    return DesktopFile::parse(QString::fromUtf8(file.readAll()), locale);
}

// The file as the last read had it if its stamp is the same, else read anew; false for a file that cannot be read.
bool cache(const Found &file, const Input &input, Result &result, int &parsed)
{
    const std::optional<Stamp> stamp = stampOf(file.path);
    if (!stamp)
        return false;
    const auto known = input.cache.constFind(file.path);
    if (known != input.cache.constEnd() && known->stamp == *stamp) {
        result.cache.insert(file.path, *known);
        return true;
    }
    ++parsed;
    result.cache.insert(file.path, {*stamp, parseFile(file.path, input.locale)});
    return true;
}

// A file of a directory that comes first takes the place of one read before under its ID, and a Hidden one takes that
// one's place away; a file that is no application or has no name leaves it, as Quickshell has it.
void merge(const Found &file, const std::optional<DesktopFile::Entry> &entry, Result &result)
{
    if (!entry)
        return;
    if (entry->hidden) {
        result.entries.remove(file.id);
        result.lowercase.remove(file.id.toLower());
        return;
    }
    if (entry->name.isEmpty())
        return;
    result.entries.insert(file.id, {file.id, file.path, *entry});
    result.lowercase.insert(file.id.toLower(), file.id);
}

// An entry that reads as the last read had it keeps its revision.
void stamp(const Input &input, Result &result)
{
    for (Listed &listed : result.entries) {
        const auto last = input.entries.constFind(listed.id);
        const bool same = last != input.entries.constEnd() && last->path == listed.path && last->entry == listed.entry;
        listed.revision = same ? last->revision : input.revision;
    }
}

QVariant listOrNull(const std::optional<QStringList> &list)
{
    return list ? QVariant(*list) : QVariant::fromValue(nullptr);
}

}

// The directories in reverse order of precedence, so the first one's files come last; one that another before it already
// resolves to is read once, as the first. A relative path is no data directory (XDG Base Directory Specification).
Result run(const Input &input)
{
    QElapsedTimer timer;
    timer.start();
    Result result;
    result.dirs = input.dirs;
    QStringList roots;
    QSet<QString> resolved;
    for (const QString &dir : input.dirs) {
        const QString canonical = QDir::isAbsolutePath(dir) ? resolve(dir, result.watches) : QString();
        if (!canonical.isEmpty() && !resolved.contains(canonical)) {
            resolved.insert(canonical);
            roots.prepend(dir);
        }
    }
    QList<Found> found;
    for (const QString &root : std::as_const(roots)) {
        QSet<QString> seen;
        list(root, {}, seen, found, result.watches);
    }
    int parsed = 0;
    for (const Found &file : std::as_const(found)) {
        if (cache(file, input, result, parsed))
            merge(file, result.cache.value(file.path).entry, result);
    }
    stamp(input, result);
    result.changed = result.entries != input.entries;
    if (result.changed) {
        for (const Listed &listed : std::as_const(result.entries))
            result.records.append(record(listed));
    }
    qCDebug(lcApps) << "read" << found.size() << "desktop files," << parsed << "parsed, in" << timer.nsecsElapsed() / 1e6 << "ms;"
                    << (result.changed ? "changed" : "unchanged");
    return result;
}

QVariantMap record(const Listed &listed)
{
    const DesktopFile::Entry &entry = listed.entry;
    QVariantList actions;
    for (const DesktopFile::Action &action : entry.actions)
        actions.append(QVariantMap{{u"id"_s, action.id}, {u"name"_s, action.name}, {u"icon"_s, action.icon}, {u"command"_s, action.command}});
    return {
        {u"id"_s, listed.id},
        {u"revision"_s, listed.revision},
        {u"path"_s, listed.path},
        {u"name"_s, entry.name},
        {u"genericName"_s, entry.genericName},
        {u"icon"_s, entry.icon},
        {u"keywords"_s, entry.keywords},
        {u"command"_s, entry.command},
        {u"workingDirectory"_s, entry.workingDirectory},
        {u"startupClass"_s, entry.startupClass},
        {u"noDisplay"_s, entry.noDisplay},
        {u"onlyShowIn"_s, listOrNull(entry.onlyShowIn)},
        {u"notShowIn"_s, listOrNull(entry.notShowIn)},
        {u"dbusActivatable"_s, entry.dbusActivatable},
        {u"implements"_s, entry.implements},
        {u"actions"_s, actions},
    };
}

}
