#include "desktopfile.h"

#include <QHash>

#include <utility>

using namespace Qt::StringLiterals;

namespace DesktopFile
{

namespace
{

struct Value {
    int fit = 0;
    QString text;
};

// A group's keys, each with the value whose locale fits best.
using Group = QHash<QString, Value>;

// A localised value takes the place of the one kept when it fits better; an unlocalised one also takes the place of one
// that does not fit at all (Desktop Entry Specification, "Localized values for keys").
void keep(Group &group, const QString &key, const Locale &keyLocale, const QString &text, const Locale &locale)
{
    const int fit = locale.fit(keyLocale);
    const auto kept = group.constFind(key);
    if (kept == group.constEnd() || fit > kept->fit || (kept->fit == 0 && keyLocale.language.isEmpty()))
        group.insert(key, {fit, text});
}

// "Name[de_DE]" as the key "Name" in de_DE; a key without brackets in no locale.
std::pair<QString, Locale> splitKey(const QString &key)
{
    const qsizetype open = key.indexOf(u'[');
    if (open == -1 || !key.endsWith(u']'))
        return {key, {}};
    return {key.left(open), Locale::parse(key.mid(open + 1, key.size() - open - 2))};
}

// Every group of the file by its name. Lines are not trimmed, and a line without "=" is skipped, as Quickshell reads them;
// only the space around "=" does not count, as the specification has it.
QHash<QString, Group> readGroups(const QString &text, const Locale &locale)
{
    QHash<QString, Group> groups;
    Group *group = nullptr;
    for (const QString &line : text.split(u'\n', Qt::SkipEmptyParts)) {
        if (line.startsWith(u'#'))
            continue;
        if (line.startsWith(u'[') && line.endsWith(u']')) {
            group = &groups[line.mid(1, line.size() - 2)];
            continue;
        }
        const qsizetype equals = line.indexOf(u'=');
        if (group == nullptr || equals == -1)
            continue;
        QString name = line.left(equals);
        while (name.endsWith(u' '))
            name.chop(1);
        qsizetype start = equals + 1;
        while (start < line.size() && line[start] == u' ')
            ++start;
        const auto [key, keyLocale] = splitKey(name);
        keep(*group, key, keyLocale, line.mid(start), locale);
    }
    return groups;
}

QString text(const Group &group, const QString &key)
{
    return group.value(key).text;
}

QStringList list(const Group &group, const QString &key)
{
    return text(group, key).split(u';', Qt::SkipEmptyParts);
}

std::optional<QStringList> optionalList(const Group &group, const QString &key)
{
    return group.contains(key) ? std::optional(list(group, key)) : std::nullopt;
}

// The escapes of a string value: \s, \n, \t, \r and \\; any other backslash stays for the quoting rules.
QString unescape(const QString &value)
{
    static const QHash<QChar, QChar> escaped = {{u's', u' '}, {u'n', u'\n'}, {u't', u'\t'}, {u'r', u'\r'}, {u'\\', u'\\'}};
    QString text;
    for (qsizetype i = 0; i < value.size(); ++i) {
        const QChar next = i + 1 < value.size() ? value[i + 1] : QChar();
        if (value[i] == u'\\' && escaped.contains(next)) {
            text += escaped.value(next);
            ++i;
        } else {
            text += value[i];
        }
    }
    return text;
}

}

Locale Locale::parse(const QString &name)
{
    Locale locale;
    QString rest = name;
    if (const qsizetype at = rest.indexOf(u'@'); at != -1) {
        locale.modifier = rest.mid(at + 1);
        rest.truncate(at);
    }
    if (const qsizetype dot = rest.indexOf(u'.'); dot != -1)
        rest.truncate(dot);
    if (const qsizetype underscore = rest.indexOf(u'_'); underscore != -1) {
        locale.country = rest.mid(underscore + 1);
        rest.truncate(underscore);
    }
    locale.language = rest;
    return locale;
}

Locale Locale::system()
{
    const QString messages = qEnvironmentVariable("LC_MESSAGES");
    return parse(messages.isEmpty() ? qEnvironmentVariable("LANG") : messages);
}

// lang_COUNTRY@MODIFIER fits best, then lang_COUNTRY, lang@MODIFIER and lang.
int Locale::fit(const Locale &key) const
{
    if (key.language != language || (!key.modifier.isEmpty() && key.modifier != modifier)
        || (!key.country.isEmpty() && key.country != country))
        return 0;
    return 1 + (key.country.isEmpty() ? 0 : 2) + (key.modifier.isEmpty() ? 0 : 1);
}

std::optional<Entry> parse(const QString &fileText, const Locale &locale)
{
    const QHash<QString, Group> groups = readGroups(fileText, locale);
    const Group main = groups.value(u"Desktop Entry"_s);
    if (text(main, u"Type"_s) != u"Application")
        return std::nullopt;
    Entry entry;
    entry.name = text(main, u"Name"_s);
    entry.genericName = text(main, u"GenericName"_s);
    entry.icon = text(main, u"Icon"_s);
    entry.startupClass = text(main, u"StartupWMClass"_s);
    entry.workingDirectory = text(main, u"Path"_s);
    entry.keywords = list(main, u"Keywords"_s);
    entry.command = splitExec(text(main, u"Exec"_s));
    entry.implements = list(main, u"Implements"_s);
    entry.onlyShowIn = optionalList(main, u"OnlyShowIn"_s);
    entry.notShowIn = optionalList(main, u"NotShowIn"_s);
    entry.noDisplay = text(main, u"NoDisplay"_s) == u"true";
    entry.hidden = text(main, u"Hidden"_s) == u"true";
    entry.dbusActivatable = text(main, u"DBusActivatable"_s) == u"true";
    for (const QString &id : list(main, u"Actions"_s)) {
        const auto action = groups.constFind(u"Desktop Action "_s + id);
        if (action != groups.constEnd())
            entry.actions.append({id, text(*action, u"Name"_s), text(*action, u"Icon"_s), splitExec(text(*action, u"Exec"_s))});
    }
    return entry;
}

// Space separates arguments outside quotes. "…" quotes with \", \`, \$ and \\ escaped inside; '…' quotes as a shell does,
// which Quickshell and GLib accept too. Outside quotes a backslash takes the next character as it is. An argument that
// ends up empty is dropped, as Quickshell drops it.
QStringList splitExec(const QString &exec)
{
    const QString value = unescape(exec);
    QStringList arguments;
    QString argument;
    QChar quote;
    const auto endArgument = [&] {
        if (!argument.isEmpty())
            arguments.append(std::exchange(argument, QString()));
    };
    for (qsizetype i = 0; i < value.size(); ++i) {
        const QChar c = value[i];
        const QChar next = i + 1 < value.size() ? value[i + 1] : QChar();
        if (quote == u'"' && c == u'\\' && QStringView(u"\"`$\\").contains(next)) {
            argument += next;
            ++i;
        } else if (!quote.isNull() && c == quote) {
            quote = QChar();
        } else if (!quote.isNull()) {
            argument += c;
        } else if (c == u' ') {
            endArgument();
        } else if (c == u'"' || c == u'\'') {
            quote = c;
        } else if ((c == u'\\' && !next.isNull()) || (c == u'%' && next == u'%')) {
            argument += next;
            ++i;
        } else if (c == u'\\' || c == u'%') {
            ++i;
        } else {
            argument += c;
        }
    }
    endArgument();
    return arguments;
}

}
