#pragma once

#include "clipboardwatcher.h"

#include <QAbstractListModel>
#include <QDateTime>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

#include <vector>

// What the clipboard held, newest first, kept in memory only and under limits: entries, bytes and the number of pinned
// ones. Pinned entries stand first and never expire. A removed entry waits in a bin until it is forgotten, `undoWindow` at most. Nothing of
// the content is written, logged or sent anywhere; only `copyBack` gives it out, as the selection.
class ClipboardHistory : public QAbstractListModel
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(ClipboardWatcher *watcher READ watcher CONSTANT FINAL)
    // Off, nothing is read, the watcher holds no connection and the list is empty; on, it starts empty.
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged FINAL)
    // When the program that owns the selection ends, the entry of its copy is offered again, if it still stands.
    Q_PROPERTY(bool keepContent MEMBER m_keepContent NOTIFY limitsChanged FINAL)
    Q_PROPERTY(int maxEntries READ maxEntries WRITE setMaxEntries NOTIFY limitsChanged FINAL)
    Q_PROPERTY(int maxPinned READ maxPinned WRITE setMaxPinned NOTIFY limitsChanged FINAL)
    // The most one text type of an entry may hold, and the most a picture may, in bytes.
    Q_PROPERTY(qint64 textLimit READ textLimit WRITE setTextLimit NOTIFY limitsChanged FINAL)
    Q_PROPERTY(qint64 imageLimit READ imageLimit WRITE setImageLimit NOTIFY limitsChanged FINAL)
    // The most all entries together may hold, in bytes; the oldest unpinned ones go first.
    Q_PROPERTY(qint64 budget READ budget WRITE setBudget NOTIFY limitsChanged FINAL)
    // How long a removed entry can come back, in milliseconds of wall-clock time.
    Q_PROPERTY(int undoWindow MEMBER m_undoWindow NOTIFY limitsChanged FINAL)
    // The program that has the keyboard, as it is told when a copy is offered; empty for none.
    Q_PROPERTY(QString activeApplication MEMBER m_activeApplication NOTIFY activeApplicationChanged FINAL)
    Q_PROPERTY(int count READ count NOTIFY countChanged FINAL)
    Q_PROPERTY(qint64 bytes READ bytes NOTIFY bytesChanged FINAL)
    Q_PROPERTY(bool undoable READ undoable NOTIFY undoableChanged FINAL)

public:
    enum Role { IdRole = Qt::UserRole + 1, KindRole, PreviewRole, LinesRole, SizeRole, TimeRole, ApplicationRole, PinnedRole };
    Q_ENUM(Role)

    explicit ClipboardHistory(QObject *parent = nullptr);
    ~ClipboardHistory() override;

    int rowCount(const QModelIndex &parent = {}) const override;
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    ClipboardWatcher *watcher() const
    {
        return m_watcher;
    }
    bool enabled() const
    {
        return m_enabled;
    }
    void setEnabled(bool enabled);
    int maxEntries() const
    {
        return m_maxEntries;
    }
    void setMaxEntries(int entries);
    int maxPinned() const
    {
        return m_maxPinned;
    }
    void setMaxPinned(int entries);
    qint64 textLimit() const
    {
        return m_watcher->textLimit();
    }
    void setTextLimit(qint64 bytes);
    qint64 imageLimit() const
    {
        return m_watcher->imageLimit();
    }
    void setImageLimit(qint64 bytes);
    qint64 budget() const
    {
        return m_budget;
    }
    void setBudget(qint64 bytes);
    int count() const
    {
        return int(m_entries.size());
    }
    qint64 bytes() const
    {
        return m_bytes;
    }
    bool undoable() const
    {
        return !m_trash.empty();
    }

    // Makes the entry the selection, with the types it holds, and moves it up. False for an unknown entry, and while the
    // watcher is not `available`, when nothing is set.
    Q_INVOKABLE bool copyBack(qint64 id);
    // The entry waits in the bin until `forget`, at most for `undoWindow`; then its bytes are freed. Returns the removal, 0
    // when nothing waits.
    Q_INVOKABLE qint64 remove(qint64 id);
    // Removes every unpinned entry, as one removal.
    Q_INVOKABLE qint64 clear();
    // Brings back the entries of the latest removal that is still in the bin, each at its place. False when there is none.
    Q_INVOKABLE bool undo();
    // The same for one removal; for 0, which is none, nothing.
    Q_INVOKABLE bool undo(qint64 removal);
    // Nobody can undo the removal any more: its bytes are freed now.
    Q_INVOKABLE void forget(qint64 removal);
    // False for an unknown entry, one that is pinned, or when `maxPinned` are.
    Q_INVOKABLE bool pin(qint64 id);
    Q_INVOKABLE void unpin(qint64 id);

signals:
    void enabledChanged();
    void limitsChanged();
    void activeApplicationChanged();
    void countChanged();
    void bytesChanged();
    void undoableChanged();

private:
    enum class Kind { Text, Html, Files, Image };
    struct Entry {
        qint64 id;
        // Grows with every copy; pinned or not, the newest copy has the highest.
        qint64 serial;
        Contents contents;
        Kind kind;
        QString preview;
        int lines;
        qint64 size;
        QDateTime time;
        QString application;
        bool pinned = false;
    };
    // The entries one removal took, and when they are freed.
    struct Removal {
        qint64 id;
        std::vector<Entry> entries;
        qint64 deadline;
    };
    // The selection's source, as far as it matters when the selection ends.
    enum class Source { None, Kept, Secret, Own };

    static bool stands(const Entry &first, const Entry &second);
    int rowOf(qint64 id) const;
    int rowFor(const Entry &entry) const;
    void reorder(int row);
    void bump(int row, const QString &application);
    void insert(Entry entry);
    Entry extract(int row);
    bool trim(int extraEntries, qint64 extraBytes);
    int oldestUnpinned() const;
    int pinnedCount() const;
    void setBytes(qint64 bytes);

    void onOffered(const QStringList &types, bool sensitive);
    void onCopied(const QStringList &types, const QVariantMap &contents);
    void onCleared();
    void offerKept();
    QVariantMap offerOf(const Entry &entry) const;

    Entry newEntry(Contents contents, qint64 size);
    qint64 bin(std::vector<Entry> entries);
    void forgetInBin(const Contents &contents, qint64 size);
    void binChanged();
    static void returnFreedMemory();
    void expire();
    void reset();

    ClipboardWatcher *m_watcher;
    bool m_enabled = false;
    bool m_keepContent = true;
    int m_maxEntries = 50;
    int m_maxPinned = 20;
    qint64 m_budget = 32 * 1024 * 1024;
    // The toast that offers the undo ends it, and a pointer can hold that toast: this only bounds a forgotten one.
    int m_undoWindow = 10 * 60 * 1000;
    QString m_activeApplication;
    QString m_applicationAtOffer;
    Source m_source = Source::None;
    // The entry the selection's source holds while it is `Kept`.
    qint64 m_keptId = 0;

    std::vector<Entry> m_entries;
    qint64 m_bytes = 0;
    qint64 m_nextId = 1;
    qint64 m_nextSerial = 1;
    qint64 m_nextRemoval = 1;
    std::vector<Removal> m_trash;
    QTimer m_expiry;
};
