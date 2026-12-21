#pragma once

#include "datacontrol.h"

#include <QObject>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#include <memory>

// What the clipboard holds, as the compositor offers it: the history's source. It sees every copy made while it runs,
// whichever window has the keyboard, reads the types the history keeps under limits and never reads what a password manager
// marks or the primary selection. The content leaves it only through `copied`; nothing of it is logged.
class ClipboardWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Without it there is no connection and no thread.
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged FINAL)
    Q_PROPERTY(bool available READ available NOTIFY availabilityChanged FINAL)
    // One sentence, empty while available or not yet known.
    Q_PROPERTY(QString unavailableReason READ unavailableReason NOTIFY availabilityChanged FINAL)
    // The most one text type of an offer may hold, in bytes; one more byte and the whole offer is dropped.
    Q_PROPERTY(qint64 textLimit READ textLimit WRITE setTextLimit NOTIFY limitsChanged FINAL)
    Q_PROPERTY(qint64 imageLimit READ imageLimit WRITE setImageLimit NOTIFY limitsChanged FINAL)
    // The most a whole offer may take to arrive, in milliseconds.
    Q_PROPERTY(int readTimeout READ readTimeout WRITE setReadTimeout NOTIFY limitsChanged FINAL)

public:
    explicit ClipboardWatcher(QObject *parent = nullptr);
    ~ClipboardWatcher() override;

    bool enabled() const
    {
        return m_enabled;
    }
    void setEnabled(bool enabled);
    bool available() const
    {
        return m_available;
    }
    QString unavailableReason() const
    {
        return m_reason;
    }
    qint64 textLimit() const
    {
        return m_limits.textBytes;
    }
    void setTextLimit(qint64 bytes);
    qint64 imageLimit() const
    {
        return m_limits.imageBytes;
    }
    void setImageLimit(qint64 bytes);
    int readTimeout() const
    {
        return m_limits.timeoutMilliseconds;
    }
    void setReadTimeout(int milliseconds);

    // Makes these types the selection, mime type to bytes, and offers them also as one that `ownOffer` recognises. Ignored while
    // not `available`.
    Q_INVOKABLE void setSelection(const QVariantMap &contents);
    // Ends our selection; `cleared` follows once the compositor has none.
    Q_INVOKABLE void clearSelection();

signals:
    void enabledChanged();
    void availabilityChanged();
    void limitsChanged();
    // A program copied: its types, and whether it marked them as secret, which are never read.
    void offered(const QStringList &types, bool sensitive);
    // The types the history keeps, mime type to bytes, all of an offer or none.
    void copied(const QStringList &types, const QVariantMap &contents);
    // An offer that was not kept: "too-large", "timeout", "unsupported" or "failed".
    void discarded(const QString &reason);
    // The selection is ours again; it is no copy.
    void ownOffer();
    // The selection has no owner.
    void cleared();

private:
    void start();
    void stop();
    void setAvailability(bool available, const QString &reason);
    template<typename Slot>
    void deliver(int generation, Slot slot);

    bool m_enabled = false;
    bool m_available = false;
    QString m_reason;
    DataControl::Limits m_limits{256 * 1024, 8 * 1024 * 1024, 2000};
    // Told apart from a stopped one's late deliveries.
    int m_generation = 0;
    std::unique_ptr<DataControl> m_control;
};
