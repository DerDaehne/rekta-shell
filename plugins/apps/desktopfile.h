#pragma once

#include <QList>
#include <QString>
#include <QStringList>

#include <optional>

// What a desktop file says, as far as the shell reads it, after the Desktop Entry Specification 1.5. Written for the shell
// and kept to what Quickshell 0.3 makes of the same file, where the shell relied on that.
namespace DesktopFile
{

// The language a file is read in, as lang_COUNTRY.ENCODING@MODIFIER names it; the encoding plays no part.
struct Locale {
    QString language;
    QString country;
    QString modifier;

    static Locale parse(const QString &name);
    // LC_MESSAGES, else LANG, as Quickshell reads it.
    static Locale system();
    // How well a key in `key`'s language fits this one, 0 for not at all; an unlocalised key fits with 0 too.
    int fit(const Locale &key) const;
};

struct Action {
    QString id;
    QString name;
    QString icon;
    QStringList command;

    bool operator==(const Action &) const = default;
};

struct Entry {
    QString name;
    QString genericName;
    QString icon;
    QString startupClass;
    QString workingDirectory;
    QStringList keywords;
    QStringList command;
    QStringList implements;
    // Unset when the file has no such key: an empty list still restricts.
    std::optional<QStringList> onlyShowIn;
    std::optional<QStringList> notShowIn;
    bool noDisplay = false;
    bool hidden = false;
    bool dbusActivatable = false;
    // In the order the Actions key lists them, each with a group of its own.
    QList<Action> actions;

    bool operator==(const Entry &) const = default;
};

// Unset unless the file's [Desktop Entry] says Type=Application.
std::optional<Entry> parse(const QString &text, const Locale &locale);

// The arguments of an Exec value, quoting resolved and field codes dropped ("%%" is a "%").
QStringList splitExec(const QString &exec);

}
