#include "clipboardwatcher.h"

#include <QLoggingCategory>

namespace
{
Q_LOGGING_CATEGORY(log, "rekta.clipboard")

QVariantMap toVariants(const Contents &contents)
{
    QVariantMap map;
    for (auto it = contents.cbegin(); it != contents.cend(); ++it)
        map.insert(it.key(), it.value());
    return map;
}

Contents fromVariants(const QVariantMap &map)
{
    Contents contents;
    for (auto it = map.cbegin(); it != map.cend(); ++it)
        contents.insert(it.key(), it.value().toByteArray());
    return contents;
}
} // namespace

ClipboardWatcher::ClipboardWatcher(QObject *parent)
    : QObject(parent)
{
}

ClipboardWatcher::~ClipboardWatcher()
{
    stop();
}

// Runs a slot of this object on the GUI thread, unless the watcher has been stopped or restarted since. The generation is
// the one start() saw: the Wayland thread never reads the member, which stop() raises on the GUI thread.
template<typename Slot>
void ClipboardWatcher::deliver(int generation, Slot slot)
{
    QMetaObject::invokeMethod(this, [this, generation, slot = std::move(slot)]() mutable {
        if (generation == m_generation)
            slot();
    }, Qt::QueuedConnection);
}

void ClipboardWatcher::start()
{
    const int generation = m_generation;
    DataControl::Handlers handlers;
    handlers.availability = [this, generation](bool available, QString reason) {
        deliver(generation, [this, available, reason = std::move(reason)] { setAvailability(available, reason); });
    };
    handlers.offered = [this, generation](QStringList types, bool sensitive) {
        deliver(generation, [this, types = std::move(types), sensitive] { emit offered(types, sensitive); });
    };
    handlers.copied = [this, generation](QStringList types, Contents contents) {
        deliver(generation, [this, types = std::move(types), contents = std::move(contents)] { emit copied(types, toVariants(contents)); });
    };
    handlers.discarded = [this, generation](QString reason) {
        deliver(generation, [this, reason = std::move(reason)] { emit discarded(reason); });
    };
    handlers.own = [this, generation] { deliver(generation, [this] { emit ownOffer(); }); };
    handlers.cleared = [this, generation] { deliver(generation, [this] { emit cleared(); }); };
    m_control = std::make_unique<DataControl>(std::move(handlers), m_limits);
}

void ClipboardWatcher::stop()
{
    ++m_generation;
    m_control.reset();
}

void ClipboardWatcher::setAvailability(bool available, const QString &reason)
{
    if (available == m_available && reason == m_reason)
        return;
    m_available = available;
    m_reason = reason;
    if (!available && !reason.isEmpty())
        qCWarning(log) << "clipboard history unavailable:" << reason;
    emit availabilityChanged();
}

void ClipboardWatcher::setEnabled(bool enabled)
{
    if (enabled == m_enabled)
        return;
    m_enabled = enabled;
    if (enabled) {
        start();
    } else {
        stop();
        setAvailability(false, {});
    }
    emit enabledChanged();
}

void ClipboardWatcher::setTextLimit(qint64 bytes)
{
    if (bytes == m_limits.textBytes)
        return;
    m_limits.textBytes = bytes;
    if (m_control)
        m_control->setLimits(m_limits);
    emit limitsChanged();
}

void ClipboardWatcher::setImageLimit(qint64 bytes)
{
    if (bytes == m_limits.imageBytes)
        return;
    m_limits.imageBytes = bytes;
    if (m_control)
        m_control->setLimits(m_limits);
    emit limitsChanged();
}

void ClipboardWatcher::setReadTimeout(int milliseconds)
{
    if (milliseconds == m_limits.timeoutMilliseconds)
        return;
    m_limits.timeoutMilliseconds = milliseconds;
    if (m_control)
        m_control->setLimits(m_limits);
    emit limitsChanged();
}

void ClipboardWatcher::setSelection(const QVariantMap &contents)
{
    if (m_control && m_available)
        m_control->setSelection(fromVariants(contents));
}

void ClipboardWatcher::clearSelection()
{
    if (m_control && m_available)
        m_control->clearSelection();
}
