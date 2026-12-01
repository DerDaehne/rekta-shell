#pragma once

#include "desktopfile.h"

#include <QHash>
#include <QMap>
#include <QSet>
#include <QStringList>
#include <QVariantList>

// One read of the applications directories, off the GUI thread: what they hold, and where a change to it would show.
namespace Scan
{

// What stat() says of a file, its link followed; a file whose stamp differs in anything is read again.
struct Stamp {
    quint64 device = 0;
    quint64 inode = 0;
    qint64 size = 0;
    qint64 modified = 0;
    qint64 changed = 0;

    bool operator==(const Stamp &) const = default;
};

struct Cached {
    Stamp stamp;
    std::optional<DesktopFile::Entry> entry;
};

// An entry as the shell lists it, under its desktop file ID, from the file `path` names under its directory. Its
// revision stays while it reads the same and changes when it reads otherwise.
struct Listed {
    QString id;
    QString path;
    DesktopFile::Entry entry;
    int revision = 0;

    bool operator==(const Listed &) const = default;
};

// What counts in a watched directory: every .desktop file and directory in it (`content`), or the entries `names` names.
struct Watch {
    bool content = false;
    QSet<QString> names;

    bool operator==(const Watch &) const = default;
};

struct Input {
    QStringList dirs;
    DesktopFile::Locale locale;
    // By the path of the file as found.
    QHash<QString, Cached> cache;
    // The last read's, to tell whether this one changed anything.
    QMap<QString, Listed> entries;
    // What this read gives an entry that is new or reads otherwise than in `entries`: above every revision they hold.
    int revision = 0;
};

struct Result {
    QStringList dirs;
    QHash<QString, Cached> cache;
    QMap<QString, Listed> entries;
    // The ID of each entry by its ID in lower case, the last one found where several are alike.
    QHash<QString, QString> lowercase;
    // By directory.
    QHash<QString, Watch> watches;
    bool changed = false;
    // The entries as records (record()), only when they changed.
    QVariantList records;
};

Result run(const Input &input);

// {id, revision, path, name, genericName, icon, keywords, command, workingDirectory, startupClass, noDisplay, onlyShowIn, notShowIn,
// dbusActivatable, implements, actions: [{id, name, icon, command}]}, onlyShowIn and notShowIn null without the key.
QVariantMap record(const Listed &listed);

}
