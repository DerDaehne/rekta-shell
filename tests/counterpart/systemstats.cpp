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
        const QStringList ids = message.arguments().value(0).toStringList();
        if (message.member() == u"sensors")
            return message.createReply(QVariant::fromValue(infos(ids)));
        if (message.member() == u"allSensors")
            return message.createReply(QVariant::fromValue(infos(m_fake->sensors().keys())));
        if (message.member() == u"sensorData") {
            m_fake->handleData(ids);
            return message.createReply(QVariant::fromValue(values(ids)));
        }
        if (message.member() == u"subscribe") {
            m_fake->handleSubscribe(ids);
            return message.createReply();
        }
        if (message.member() == u"unsubscribe") {
            m_fake->handleUnsubscribe(ids);
            return message.createReply();
        }
        return message.createErrorReply(QDBusError::UnknownMethod, u"no such call: %1"_s.arg(message.member()));
    }

    SensorInfoMap infos(const QStringList &ids) const
    {
        SensorInfoMap infos;
        for (const QString &id : ids) {
            if (m_fake->sensors().contains(id))
                infos.insert(id, infoOf(m_fake->sensors().value(id)));
        }
        return infos;
    }

    SensorValueList values(const QStringList &ids) const
    {
        SensorValueList values;
        for (const QString &id : ids) {
            if (m_fake->sensors().contains(id))
                values.append({id, QDBusVariant(m_fake->sensors().value(id).value)});
        }
        return values;
    }

    FakeSystemStats *m_fake;
};

}


FakeSystemStats::FakeSystemStats(QObject *parent)
    : QObject(parent)
    , m_connection(QDBusConnection::connectToBus(QDBusConnection::SessionBus, QUuid::createUuid().toString()))
{
    qDBusRegisterMetaType<SensorInfo>();
    qDBusRegisterMetaType<SensorInfoMap>();
    qDBusRegisterMetaType<SensorValue>();
    qDBusRegisterMetaType<SensorValueList>();
    m_connection.registerVirtualObject(objectPath, new SystemStatsObject(this), QDBusConnection::SubPath);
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
    if (running)
        m_connection.interface()->registerService(u"org.kde.ksystemstats1"_s,
                                                  QDBusConnectionInterface::ReplaceExistingService,
                                                  QDBusConnectionInterface::AllowReplacement);
    else
        m_connection.interface()->unregisterService(u"org.kde.ksystemstats1"_s);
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

void FakeSystemStats::send(const QString &id, double value)
{
    if (auto sensor = m_sensors.find(id); sensor != m_sensors.end())
        sensor->value = value;
    QDBusMessage message = QDBusMessage::createSignal(objectPath, interfaceName, u"newSensorData"_s);
    message.setArguments({QVariant::fromValue(SensorValueList{{id, QDBusVariant(value)}})});
    m_connection.send(message);
}

void FakeSystemStats::handleSubscribe(const QStringList &ids)
{
    for (const QString &id : ids) {
        m_subscribeCalls[id]++;
        if (!m_subscribed.contains(id))
            m_subscribed.append(id);
    }
    Q_EMIT subscribedChanged();
}

void FakeSystemStats::handleData(const QStringList &ids)
{
    for (const QString &id : ids)
        m_dataCalls[id]++;
}

void FakeSystemStats::handleUnsubscribe(const QStringList &ids)
{
    for (const QString &id : ids) {
        m_unsubscribeCalls[id]++;
        m_subscribed.removeAll(id);
    }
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

int FakeSystemStats::dataCalls(const QString &id) const
{
    return m_dataCalls.value(id);
}

void FakeSystemStats::forget()
{
    m_subscribeCalls.clear();
    m_unsubscribeCalls.clear();
    m_dataCalls.clear();
}
