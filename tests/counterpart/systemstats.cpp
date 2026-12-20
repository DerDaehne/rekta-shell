#include "systemstats.h"

#include <QDBusArgument>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusVirtualObject>
#include <QDBusVariant>
#include <QUuid>

using namespace Qt::StringLiterals;

namespace
{

const auto objectPath = u"/org/kde/ksystemstats1"_s;
const auto interfaceName = u"org.kde.ksystemstats1"_s;

// The daemon's SensorInfo on the wire: (sssuidd), the variant type, the unit, the range.
struct SensorInfo {
    QString name;
    QString shortName;
    QString description;
    uint variantType = QMetaType::Double;
    int unit = 0;
    double minimum = 0;
    double maximum = 0;
};

// One entry of newSensorData: (sv).
struct SensorValue {
    QString id;
    QDBusVariant value;
};

QDBusArgument &operator<<(QDBusArgument &argument, const SensorInfo &info)
{
    argument.beginStructure();
    argument << info.name << info.shortName << info.description << info.variantType << info.unit << info.minimum << info.maximum;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator>>(const QDBusArgument &argument, SensorInfo &info)
{
    argument.beginStructure();
    argument >> info.name >> info.shortName >> info.description >> info.variantType >> info.unit >> info.minimum >> info.maximum;
    argument.endStructure();
    return argument;
}

QDBusArgument &operator<<(QDBusArgument &argument, const SensorValue &sample)
{
    argument.beginStructure();
    argument << sample.id << sample.value;
    argument.endStructure();
    return argument;
}

const QDBusArgument &operator>>(const QDBusArgument &argument, SensorValue &sample)
{
    argument.beginStructure();
    argument >> sample.id >> sample.value;
    argument.endStructure();
    return argument;
}

using SensorInfoMap = QMap<QString, SensorInfo>;
using SensorValueList = QList<SensorValue>;

SensorInfo infoOf(const FakeSystemStats::Sensor &sensor)
{
    return {sensor.name, {}, {}, QMetaType::Double, sensor.unit, sensor.minimum, sensor.maximum};
}

class SystemStatsObject : public QDBusVirtualObject
{
public:
    explicit SystemStatsObject(FakeSystemStats *fake)
        : QDBusVirtualObject(fake)
        , m_fake(fake)
    {
    }

    QString introspect(const QString &) const override
    {
        return {};
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        if (message.interface() != interfaceName)
            return false;
        connection.send(reply(message));
        return true;
    }

private:
    QDBusMessage reply(const QDBusMessage &message) const
    {
        m_fake->handleCall();
        const QStringList ids = message.arguments().value(0).toStringList();
        if (message.member() == u"sensors")
            return message.createReply(QVariant::fromValue(infos(ids)));
        if (message.member() == u"subscribe") {
            if (m_fake->refusing())
                return message.createErrorReply(QDBusError::Failed, u"refused"_s);
            m_fake->handleSubscribe(message.service(), known(ids));
            return message.createReply();
        }
        if (message.member() == u"unsubscribe") {
            m_fake->handleUnsubscribe(message.service(), ids);
            return message.createReply();
        }
        return message.createErrorReply(QDBusError::UnknownMethod, u"no such call: %1"_s.arg(message.member()));
    }

    // The daemon skips what it does not measure.
    QStringList known(const QStringList &ids) const
    {
        QStringList present;
        for (const QString &id : ids) {
            if (m_fake->sensors().contains(id))
                present.append(id);
        }
        return present;
    }

    SensorInfoMap infos(const QStringList &ids) const
    {
        SensorInfoMap infos;
        for (const QString &id : known(ids))
            infos.insert(id, infoOf(m_fake->sensors().value(id)));
        return infos;
    }

    FakeSystemStats *m_fake;
};

}

FakeSystemStats::FakeSystemStats(QObject *parent)
    : QObject(parent)
    , m_connection(QDBusConnection::connectToBus(QDBusConnection::SessionBus, QUuid::createUuid().toString()))
    , m_watcher(QString(), m_connection, QDBusServiceWatcher::WatchForUnregistration)
{
    qDBusRegisterMetaType<SensorInfo>();
    qDBusRegisterMetaType<SensorInfoMap>();
    qDBusRegisterMetaType<SensorValue>();
    qDBusRegisterMetaType<SensorValueList>();
    m_connection.registerVirtualObject(objectPath, new SystemStatsObject(this), QDBusConnection::SubPath);
    connect(&m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, &FakeSystemStats::clientLeft);
    setRunning(true);
}

FakeSystemStats::~FakeSystemStats()
{
    QDBusConnection::disconnectFromBus(m_connection.name());
}

void FakeSystemStats::setRunning(bool running)
{
    if (running == m_running)
        return;
    m_running = running;
    if (running) {
        m_connection.interface()->registerService(u"org.kde.ksystemstats1"_s,
                                                  QDBusConnectionInterface::ReplaceExistingService,
                                                  QDBusConnectionInterface::AllowReplacement);
    } else {
        m_connection.interface()->unregisterService(u"org.kde.ksystemstats1"_s);
        for (const QString &client : m_clients.keys())
            m_watcher.removeWatchedService(client);
        m_clients.clear();
        refreshSubscribed();
        Q_EMIT clientsChanged();
    }
    Q_EMIT runningChanged();
}

void FakeSystemStats::addSensor(const QString &id, const QString &name, int unit, double minimum, double maximum)
{
    m_sensors.insert(id, {name, unit, minimum, maximum});
}

void FakeSystemStats::removeSensor(const QString &id)
{
    m_sensors.remove(id);
}

namespace
{

void sendFrame(QDBusConnection &connection, const QString &client, const SensorValueList &frame)
{
    QDBusMessage message = QDBusMessage::createTargetedSignal(client, objectPath, interfaceName, u"newSensorData"_s);
    message.setArguments({QVariant::fromValue(frame)});
    connection.send(message);
}

}

void FakeSystemStats::send(const QString &id, double value)
{
    for (auto client = m_clients.cbegin(); client != m_clients.cend(); ++client) {
        if (client.value().contains(id))
            sendFrame(m_connection, client.key(), {{id, QDBusVariant(value)}});
    }
}

void FakeSystemStats::sendRaw(const QVariantList &ids, const QVariantList &values)
{
    SensorValueList frame;
    for (qsizetype at = 0; at < ids.size(); ++at)
        frame.append({ids.at(at).toString(), QDBusVariant(values.value(at))});
    for (const QString &client : m_clients.keys())
        sendFrame(m_connection, client, frame);
}

void FakeSystemStats::handleCall()
{
    ++m_calls;
    Q_EMIT callsChanged();
}

void FakeSystemStats::handleSubscribe(const QString &client, const QStringList &ids)
{
    m_watcher.addWatchedService(client);
    QStringList &mine = m_clients[client];
    for (const QString &id : ids) {
        m_subscribeCalls[id]++;
        if (!mine.contains(id))
            mine.append(id);
    }
    refreshSubscribed();
    Q_EMIT clientsChanged();
}

void FakeSystemStats::handleUnsubscribe(const QString &client, const QStringList &ids)
{
    for (const QString &id : ids) {
        m_unsubscribeCalls[id]++;
        m_clients[client].removeAll(id);
    }
    refreshSubscribed();
}

void FakeSystemStats::clientLeft(const QString &client)
{
    if (!m_clients.contains(client))
        return;
    m_clients.remove(client);
    m_watcher.removeWatchedService(client);
    ++m_departures;
    refreshSubscribed();
    Q_EMIT clientsChanged();
}

void FakeSystemStats::refreshSubscribed()
{
    QStringList all;
    for (const QStringList &ids : std::as_const(m_clients)) {
        for (const QString &id : ids) {
            if (!all.contains(id))
                all.append(id);
        }
    }
    m_subscribed = all;
    Q_EMIT subscribedChanged();
}

int FakeSystemStats::subscribeCalls(const QString &id) const
{
    return m_subscribeCalls.value(id);
}

int FakeSystemStats::unsubscribeCalls(const QString &id) const
{
    return m_unsubscribeCalls.value(id);
}

void FakeSystemStats::forget()
{
    m_subscribeCalls.clear();
    m_unsubscribeCalls.clear();
    m_departures = 0;
    m_calls = 0;
    Q_EMIT clientsChanged();
    Q_EMIT callsChanged();
}
