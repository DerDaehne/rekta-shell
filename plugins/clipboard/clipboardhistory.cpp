#include "clipboardhistory.h"

#include <algorithm>
#include <dlfcn.h>
#include <malloc.h>

using namespace Qt::StringLiterals;

namespace
{
constexpr int previewLength = 200;

const QString textUtf8 = u"text/plain;charset=utf-8"_s;
const QString textPlain = u"text/plain"_s;
const QString html = u"text/html"_s;
const QString uriList = u"text/uri-list"_s;

bool isPicture(const QString &type)
{
    return type.startsWith("image/"_L1);
}

// What an entry keeps of an offer: the text, the HTML only beside a text, the list of files and the first picture.
Contents keptContents(const QVariantMap &offered)
{
    Contents kept;
    for (const QString &type : {textUtf8, textPlain}) {
        if (offered.contains(type)) {
            kept.insert(type, offered.value(type).toByteArray());
            break;
        }
    }
    if (!kept.isEmpty() && offered.contains(html))
        kept.insert(html, offered.value(html).toByteArray());
    if (offered.contains(uriList))
        kept.insert(uriList, offered.value(uriList).toByteArray());
    for (auto it = offered.cbegin(); it != offered.cend(); ++it) {
        if (isPicture(it.key())) {
            kept.insert(it.key(), it.value().toByteArray());
            break;
        }
    }
    return kept;
}

qint64 sizeOf(const Contents &contents)
{
    qint64 size = 0;
    for (const QByteArray &bytes : contents)
        size += bytes.size();
    return size;
}

QByteArray textOf(const Contents &contents)
{
    for (const QString &type : {textUtf8, textPlain}) {
        if (contents.contains(type))
            return contents.value(type);
    }
    return contents.value(uriList);
}

// The first line that is not blank, at most `previewLength` characters of it.
QString previewOf(const QByteArray &text)
{
    const auto blank = [](char c) { return c == ' ' || c == '\t' || c == '\r' || c == '\n'; };
    qsizetype start = 0;
    while (start < text.size() && blank(text.at(start)))
        ++start;
    qsizetype end = start;
    while (end < text.size() && text.at(end) != '\n' && text.at(end) != '\r' && end - start < previewLength * 4)
        ++end;
    QString line = QString::fromUtf8(text.constData() + start, end - start).trimmed().left(previewLength);
    if (!line.isEmpty() && line.back().isHighSurrogate())
        line.chop(1);
    return line;
}

int linesOf(const QByteArray &text)
{
    if (text.isEmpty())
        return 0;
    return int(text.count('\n')) + (text.back() == '\n' ? 0 : 1);
}
} // namespace

ClipboardHistory::ClipboardHistory(QObject *parent)
    : QAbstractListModel(parent)
    , m_watcher(new ClipboardWatcher(this))
{
    m_expiry.setSingleShot(true);
    connect(&m_expiry, &QTimer::timeout, this, &ClipboardHistory::expire);
    connect(m_watcher, &ClipboardWatcher::offered, this, &ClipboardHistory::onOffered);
    connect(m_watcher, &ClipboardWatcher::copied, this, &ClipboardHistory::onCopied);
    connect(m_watcher, &ClipboardWatcher::ownOffer, this, [this] { m_source = Source::Own; });
    connect(m_watcher, &ClipboardWatcher::cleared, this, &ClipboardHistory::onCleared);
}

ClipboardHistory::~ClipboardHistory() = default;

int ClipboardHistory::rowCount(const QModelIndex &parent) const
{
    return parent.isValid() ? 0 : count();
}

QHash<int, QByteArray> ClipboardHistory::roleNames() const
{
    return {{IdRole, "id"}, {KindRole, "kind"}, {PreviewRole, "preview"}, {LinesRole, "lines"}, {SizeRole, "size"},
            {TimeRole, "time"}, {ApplicationRole, "application"}, {PinnedRole, "pinned"}};
}

QVariant ClipboardHistory::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= count())
        return {};
    const Entry &entry = m_entries[index.row()];
    switch (role) {
    case IdRole:
        return entry.id;
    case KindRole:
        return QStringList{u"text"_s, u"html"_s, u"files"_s, u"image"_s}.at(int(entry.kind));
    case PreviewRole:
        return entry.preview;
    case LinesRole:
        return entry.lines;
    case SizeRole:
        return entry.size;
    case TimeRole:
        return entry.time;
    case ApplicationRole:
        return entry.application;
    case PinnedRole:
        return entry.pinned;
    }
    return {};
}

// Pinned entries stand first; within each group the newest copy stands first.
bool ClipboardHistory::stands(const Entry &first, const Entry &second)
{
    if (first.pinned != second.pinned)
        return first.pinned;
    return first.serial > second.serial;
}

int ClipboardHistory::rowOf(qint64 id) const
{
    const auto it = std::find_if(m_entries.begin(), m_entries.end(), [id](const Entry &entry) { return entry.id == id; });
    return it == m_entries.end() ? -1 : int(it - m_entries.begin());
}

int ClipboardHistory::rowFor(const Entry &entry) const
{
    return int(std::count_if(m_entries.begin(), m_entries.end(), [&entry](const Entry &other) { return stands(other, entry); }));
}

// Puts the entry at the row its pinning and serial call for.
void ClipboardHistory::reorder(int row)
{
    const int target = rowFor(m_entries[row]);
    if (target == row)
        return;
    beginMoveRows({}, row, row, {}, target > row ? target + 1 : target);
    if (target > row)
        std::rotate(m_entries.begin() + row, m_entries.begin() + row + 1, m_entries.begin() + target + 1);
    else
        std::rotate(m_entries.begin() + target, m_entries.begin() + row, m_entries.begin() + row + 1);
    endMoveRows();
}

// A copy of what is there already: it stands first again, with the time and the program of this copy.
void ClipboardHistory::bump(int row, const QString &application)
{
    Entry &entry = m_entries[row];
    entry.serial = m_nextSerial++;
    entry.time = QDateTime::currentDateTime();
    entry.application = application;
    const qint64 id = entry.id;
    reorder(row);
    const int now = rowOf(id);
    emit dataChanged(index(now), index(now), {TimeRole, ApplicationRole});
}

void ClipboardHistory::setBytes(qint64 bytes)
{
    if (bytes == m_bytes)
        return;
    m_bytes = bytes;
    emit bytesChanged();
}

void ClipboardHistory::insert(Entry entry)
{
    const int row = rowFor(entry);
    beginInsertRows({}, row, row);
    const qint64 size = entry.size;
    m_entries.insert(m_entries.begin() + row, std::move(entry));
    endInsertRows();
    setBytes(m_bytes + size);
    emit countChanged();
}

ClipboardHistory::Entry ClipboardHistory::extract(int row)
{
    beginRemoveRows({}, row, row);
    Entry entry = std::move(m_entries[row]);
    m_entries.erase(m_entries.begin() + row);
    endRemoveRows();
    setBytes(m_bytes - entry.size);
    emit countChanged();
    return entry;
}

int ClipboardHistory::oldestUnpinned() const
{
    for (int row = count() - 1; row >= 0; --row) {
        if (!m_entries[row].pinned)
            return row;
    }
    return -1;
}

int ClipboardHistory::pinnedCount() const
{
    return int(std::count_if(m_entries.begin(), m_entries.end(), [](const Entry &entry) { return entry.pinned; }));
}

// Lets the oldest unpinned entries go until `extraEntries` more entries and `extraBytes` more bytes fit; false when
// they cannot, because the pinned ones alone hold too much.
bool ClipboardHistory::trim(int extraEntries, qint64 extraBytes)
{
    while (count() + extraEntries > m_maxEntries || m_bytes + extraBytes > m_budget) {
        const int row = oldestUnpinned();
        if (row < 0)
            return false;
        extract(row);
    }
    return true;
}

void ClipboardHistory::onOffered(const QStringList &, bool sensitive)
{
    m_source = sensitive ? Source::Secret : Source::None;
    m_applicationAtOffer = m_activeApplication;
}

ClipboardHistory::Entry ClipboardHistory::newEntry(Contents contents, qint64 size)
{
    const bool picture = std::any_of(contents.keyBegin(), contents.keyEnd(), isPicture);
    const Kind kind = picture ? Kind::Image : contents.contains(uriList) ? Kind::Files : contents.contains(html) ? Kind::Html : Kind::Text;
    const QByteArray text = textOf(contents);
    return {m_nextId++, m_nextSerial++, std::move(contents), kind, previewOf(text), linesOf(text), size, QDateTime::currentDateTime(), m_applicationAtOffer};
}

void ClipboardHistory::onCopied(const QStringList &, const QVariantMap &offered)
{
    m_source = Source::None;
    Contents kept = keptContents(offered);
    const qint64 size = sizeOf(kept);
    if (kept.isEmpty() || size > m_budget)
        return;

    forgetInBin(kept, size);
    const auto same = std::find_if(m_entries.begin(), m_entries.end(), [&](const Entry &entry) { return entry.size == size && entry.contents == kept; });
    if (same != m_entries.end()) {
        m_keptId = same->id;
        bump(int(same - m_entries.begin()), m_applicationAtOffer);
        m_source = Source::Kept;
        return;
    }
    if (!trim(1, size))
        return;
    Entry entry = newEntry(std::move(kept), size);
    m_keptId = entry.id;
    insert(std::move(entry));
    m_source = Source::Kept;
}

void ClipboardHistory::onCleared()
{
    const bool ended = m_source == Source::Kept;
    m_source = Source::None;
    if (ended && m_keepContent && m_enabled)
        offerKept();
}

void ClipboardHistory::offerKept()
{
    const int row = rowOf(m_keptId);
    if (row >= 0)
        m_watcher->setSelection(offerOf(m_entries[row]));
}

// The types the entry holds; a text is offered under both names, as programs ask for either.
QVariantMap ClipboardHistory::offerOf(const Entry &entry) const
{
    QVariantMap offer;
    for (auto it = entry.contents.cbegin(); it != entry.contents.cend(); ++it)
        offer.insert(it.key(), it.value());
    const QByteArray text = textOf(entry.contents);
    if (entry.contents.contains(textUtf8) || entry.contents.contains(textPlain)) {
        offer.insert(textUtf8, text);
        offer.insert(textPlain, text);
    }
    return offer;
}

bool ClipboardHistory::copyBack(qint64 id)
{
    const int row = rowOf(id);
    if (row < 0 || !m_watcher->available())
        return false;
    m_watcher->setSelection(offerOf(m_entries[row]));
    bump(row, m_entries[row].application);
    return true;
}

qint64 ClipboardHistory::bin(std::vector<Entry> entries)
{
    if (entries.empty() || m_undoWindow <= 0)
        return 0;
    const qint64 removal = m_nextRemoval++;
    m_trash.push_back({removal, std::move(entries), QDateTime::currentMSecsSinceEpoch() + m_undoWindow});
    binChanged();
    return removal;
}

qint64 ClipboardHistory::remove(qint64 id)
{
    const int row = rowOf(id);
    if (row < 0)
        return 0;
    std::vector<Entry> removed;
    removed.push_back(extract(row));
    return bin(std::move(removed));
}

qint64 ClipboardHistory::clear()
{
    std::vector<Entry> removed;
    for (int row = oldestUnpinned(); row >= 0; row = oldestUnpinned())
        removed.push_back(extract(row));
    return bin(std::move(removed));
}

bool ClipboardHistory::undo()
{
    return !m_trash.empty() && undo(m_trash.back().id);
}

bool ClipboardHistory::undo(qint64 id)
{
    expire();
    const auto found = std::find_if(m_trash.rbegin(), m_trash.rend(), [id](const Removal &removal) { return removal.id == id; });
    if (found == m_trash.rend())
        return false;
    Removal removal = std::move(*found);
    m_trash.erase(std::next(found).base());
    binChanged();
    bool restored = false;
    for (Entry &entry : removal.entries) {
        entry.pinned = entry.pinned && pinnedCount() < m_maxPinned;
        if (!trim(1, entry.size))
            continue;
        insert(std::move(entry));
        restored = true;
    }
    return restored;
}

void ClipboardHistory::forget(qint64 id)
{
    if (std::erase_if(m_trash, [id](const Removal &removal) { return removal.id == id; }) == 0)
        return;
    returnFreedMemory();
    binChanged();
}

bool ClipboardHistory::pin(qint64 id)
{
    const int row = rowOf(id);
    if (row < 0 || m_entries[row].pinned || pinnedCount() >= m_maxPinned)
        return false;
    m_entries[row].pinned = true;
    reorder(row);
    const int now = rowOf(id);
    emit dataChanged(index(now), index(now), {PinnedRole});
    return true;
}

void ClipboardHistory::unpin(qint64 id)
{
    const int row = rowOf(id);
    if (row < 0 || !m_entries[row].pinned)
        return;
    m_entries[row].pinned = false;
    reorder(row);
    const int now = rowOf(id);
    emit dataChanged(index(now), index(now), {PinnedRole});
}

// A copy of what waits in the bin supersedes it: the same content never stands twice, not even after an undo.
void ClipboardHistory::forgetInBin(const Contents &contents, qint64 size)
{
    const auto same = [&](const Entry &entry) { return entry.size == size && entry.contents == contents; };
    for (Removal &removal : m_trash)
        std::erase_if(removal.entries, same);
    const bool changed = std::erase_if(m_trash, [](const Removal &removal) { return removal.entries.empty(); }) > 0;
    if (changed)
        binChanged();
}

void ClipboardHistory::binChanged()
{
    if (m_trash.empty()) {
        m_expiry.stop();
    } else {
        const auto next = std::min_element(m_trash.begin(), m_trash.end(), [](const Removal &first, const Removal &second) { return first.deadline < second.deadline; });
        m_expiry.start(int(std::max<qint64>(1, next->deadline - QDateTime::currentMSecsSinceEpoch())));
    }
    emit undoableChanged();
}

// Allocators keep freed megabytes resident: Quickshell links jemalloc, which takes them back on purge, otherwise glibc
// does on trim. Runs only when a removal ends, never per copy. Arena 4096 is jemalloc's "all arenas".
void ClipboardHistory::returnFreedMemory()
{
    using Mallctl = int (*)(const char *, void *, size_t *, void *, size_t);
    if (const auto mallctl = reinterpret_cast<Mallctl>(dlsym(RTLD_DEFAULT, "mallctl")))
        mallctl("arena.4096.purge", nullptr, nullptr, nullptr, 0);
    else
        malloc_trim(0);
}

// Frees what has waited its time; the clock decides, so a late timer never stretches a window.
void ClipboardHistory::expire()
{
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (std::erase_if(m_trash, [now](const Removal &removal) { return removal.deadline <= now; }) > 0)
        returnFreedMemory();
    binChanged();
}

void ClipboardHistory::reset()
{
    beginResetModel();
    m_entries = {};
    m_trash = {};
    endResetModel();
    returnFreedMemory();
    m_source = Source::None;
    setBytes(0);
    emit countChanged();
    binChanged();
}

void ClipboardHistory::setEnabled(bool enabled)
{
    if (enabled == m_enabled)
        return;
    m_enabled = enabled;
    m_watcher->setEnabled(enabled);
    if (!enabled)
        reset();
    emit enabledChanged();
}

void ClipboardHistory::setMaxEntries(int entries)
{
    if (entries == m_maxEntries)
        return;
    m_maxEntries = entries;
    trim(0, 0);
    emit limitsChanged();
}

void ClipboardHistory::setMaxPinned(int entries)
{
    if (entries == m_maxPinned)
        return;
    m_maxPinned = entries;
    emit limitsChanged();
}

void ClipboardHistory::setTextLimit(qint64 bytes)
{
    if (bytes == textLimit())
        return;
    m_watcher->setTextLimit(bytes);
    emit limitsChanged();
}

void ClipboardHistory::setImageLimit(qint64 bytes)
{
    if (bytes == imageLimit())
        return;
    m_watcher->setImageLimit(bytes);
    emit limitsChanged();
}

void ClipboardHistory::setBudget(qint64 bytes)
{
    if (bytes == m_budget)
        return;
    m_budget = bytes;
    trim(0, 0);
    emit limitsChanged();
}
