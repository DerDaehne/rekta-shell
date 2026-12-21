#include "fakenetworkmanager.h"

#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QJSValue>
#include <QUuid>

#include <algorithm>

using namespace Qt::StringLiterals;

namespace
{

const auto managerPath = u"/org/freedesktop/NetworkManager"_s;
const auto managerInterface = u"org.freedesktop.NetworkManager"_s;
const auto activeInterface = u"org.freedesktop.NetworkManager.Connection.Active"_s;
const auto connectionPrefix = u"/org/freedesktop/NetworkManager/ActiveConnection/"_s;
const auto probePath = u"/probe"_s;

QList<QDBusObjectPath> asObjectPaths(const QStringList &paths)
{
    QList<QDBusObjectPath> objectPaths;
    for (const QString &path : paths)
        objectPaths.append(QDBusObjectPath(path));
    return objectPaths;
}

class ManagerObject : public QDBusVirtualObject
{
public:
    explicit ManagerObject(FakeNetworkManager *fake)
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
        m_fake->recordRead(message.path());
        connection.send(reply(message));
        return true;
    }

private:
    QDBusMessage reply(const QDBusMessage &message) const
    {
        const QVariantList arguments = message.arguments();
        if (message.member() == u"Get"_s && message.path() == managerPath && arguments.value(1) == u"ActiveConnections"_s) {
            if (m_fake->failsReads())
                return message.createErrorReply(QDBusError::Failed, u"the stand-in fails its reads"_s);
            const QVariant answer = m_fake->activeConnectionsAnswer();
            return message.createReply(QVariant::fromValue(QDBusVariant(answer.isValid() ? answer : QVariant::fromValue(asObjectPaths(m_fake->paths())))));
        }
        if (message.member() == u"GetAll"_s && !m_fake->properties(message.path()).isEmpty())
            return message.createReply(QVariant::fromValue(m_fake->properties(message.path())));
        return message.createErrorReply(QDBusError::UnknownObject, u"no such object or call: %1 %2"_s.arg(message.path(), message.member()));
    }

    FakeNetworkManager *m_fake;
};

}

FakeNetworkManager::FakeNetworkManager(QObject *parent)
    : QObject(parent)
    , m_connection(QDBusConnection::connectToBus(QDBusConnection::SessionBus, QUuid::createUuid().toString()))
{
    m_connection.registerVirtualObject(managerPath, new ManagerObject(this), QDBusConnection::SubPath);
    setRunning(true);
}

FakeNetworkManager::~FakeNetworkManager()
{
    if (m_monitor) {
        m_monitor->kill();
        m_monitor->waitForFinished();
    }
    QDBusConnection::disconnectFromBus(m_connection.name());
}

void FakeNetworkManager::setRunning(bool running)
{
    if (running == m_running)
        return;
    m_running = running;
    if (running)
        m_connection.interface()->registerService(managerInterface,
                                                  QDBusConnectionInterface::ReplaceExistingService,
                                                  QDBusConnectionInterface::AllowReplacement);
    else
        m_connection.interface()->unregisterService(managerInterface);
    Q_EMIT runningChanged();
}

QStringList FakeNetworkManager::paths() const
{
    QStringList paths;
    for (const Connection &connection : m_connections)
        paths.append(connection.path);
    return paths;
}

QVariantMap FakeNetworkManager::properties(const QString &path) const
{
    for (const Connection &connection : m_connections) {
        if (connection.path == path)
            return connection.properties;
    }
    return {};
}

QVariant FakeNetworkManager::activeConnectionsAnswer() const
{
    return m_activeConnectionsAnswer;
}

void FakeNetworkManager::recordRead(const QString &path)
{
    m_reads.append(path);
}

void FakeNetworkManager::announce(const QString &path, const QString &interfaceName, const QVariantMap &changed)
{
    QDBusMessage message = QDBusMessage::createSignal(path, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s);
    message.setArguments({interfaceName, changed, QStringList()});
    m_connection.send(message);
}

QString FakeNetworkManager::addConnection(const QString &id, const QString &type, bool vpn, uint state)
{
    return addRawConnection({{u"Id"_s, id}, {u"Type"_s, type}, {u"Vpn"_s, vpn}, {u"State"_s, state}});
}

QString FakeNetworkManager::addRawConnection(const QVariantMap &properties)
{
    const QString path = connectionPrefix + QString::number(++m_lastNumber);
    m_connections.append({path, properties});
    announce(managerPath, managerInterface, {{u"ActiveConnections"_s, QVariant::fromValue(asObjectPaths(paths()))}});
    return path;
}

void FakeNetworkManager::removeConnection(const QString &path)
{
    m_connections.removeIf([&path](const Connection &connection) {
        return connection.path == path;
    });
    announce(managerPath, managerInterface, {{u"ActiveConnections"_s, QVariant::fromValue(asObjectPaths(paths()))}});
}

void FakeNetworkManager::setState(const QString &path, uint state)
{
    for (Connection &connection : m_connections) {
        if (connection.path == path)
            connection.properties.insert(u"State"_s, state);
    }
    announce(path, activeInterface, {{u"State"_s, state}});
}

void FakeNetworkManager::changeOther(const QString &path)
{
    announce(path, path == managerPath ? managerInterface : activeInterface, {{u"Default"_s, true}});
}

void FakeNetworkManager::answerActiveConnectionsWith(const QVariant &value)
{
    // Some Qt builds hand a JavaScript array through a QVariant parameter as a QJSValue, which QtDBus cannot marshal.
    m_activeConnectionsAnswer = value.metaType() == QMetaType::fromType<QJSValue>() ? value.value<QJSValue>().toVariant() : value;
}

void FakeNetworkManager::announceRaw(const QString &path, const QVariantList &arguments)
{
    QDBusMessage message = QDBusMessage::createSignal(path, u"org.freedesktop.DBus.Properties"_s, u"PropertiesChanged"_s);
    message.setArguments(arguments);
    m_connection.send(message);
}

int FakeNetworkManager::readsAt(const QString &prefix) const
{
    return std::count_if(m_reads.cbegin(), m_reads.cend(), [&prefix](const QString &path) {
        return path.startsWith(prefix);
    });
}

void FakeNetworkManager::forgetCalls()
{
    m_reads.clear();
}

void FakeNetworkManager::watchMatches()
{
    if (m_monitor)
        return;
    m_monitor = new QProcess(this);
    m_monitor->start(u"dbus-monitor"_s,
                     {u"--session"_s, u"type='method_call',interface='org.freedesktop.DBus',member='AddMatch'"_s,
                      u"type='method_call',interface='org.freedesktop.DBus',member='RemoveMatch'"_s,
                      u"type='method_call',destination='org.freedesktop.NetworkManager'"_s});
    m_monitor->waitForStarted();
    // A rule of its own is seen once the monitor has joined; each try is a round trip to the bus.
    const QString rule = u"type='signal',path='%1'"_s.arg(probePath);
    for (int tries = 0; tries < 100 && !m_monitorJoined; ++tries) {
        m_connection.send(QDBusMessage::createMethodCall(u"org.freedesktop.DBus"_s, u"/org/freedesktop/DBus"_s, u"org.freedesktop.DBus"_s, u"AddMatch"_s) << rule);
        m_connection.send(QDBusMessage::createMethodCall(u"org.freedesktop.DBus"_s, u"/org/freedesktop/DBus"_s, u"org.freedesktop.DBus"_s, u"RemoveMatch"_s) << rule);
        m_monitor->waitForReadyRead(50);
        readMonitor();
    }
}

int FakeNetworkManager::callsToManager()
{
    readMonitor();
    return m_callsToManager;
}

void FakeNetworkManager::failReads(bool fail)
{
    m_failReads = fail;
}

int FakeNetworkManager::connectionMatches()
{
    readMonitor();
    return m_connectionMatches;
}

// A rule is the string argument on the line after the call's header.
void FakeNetworkManager::readMonitor()
{
    if (!m_monitor)
        return;
    m_monitor->waitForReadyRead(20);
    m_monitorOutput += m_monitor->readAllStandardOutput();
    qsizetype end;
    while ((end = m_monitorOutput.indexOf('\n')) >= 0) {
        const QString line = QString::fromUtf8(m_monitorOutput.left(end));
        m_monitorOutput.remove(0, end + 1);
        if (line.startsWith(u"method call"_s)) {
            if (line.contains(u" destination=org.freedesktop.NetworkManager "_s))
                ++m_callsToManager;
            m_pendingMatchChange = line.contains(u"member=AddMatch"_s) ? 1 : line.contains(u"member=RemoveMatch"_s) ? -1 : 0;
            continue;
        }
        if (!line.startsWith(u"   string \""_s))
            continue;
        if (line.contains(u"path='%1'"_s.arg(probePath)))
            m_monitorJoined = true;
        if (line.contains(u"path='%1"_s.arg(connectionPrefix)))
            m_connectionMatches += m_pendingMatchChange;
        m_pendingMatchChange = 0;
    }
}

bool FakeNetworkManager::hasAccessibleAttached(QObject *item) const
{
    const QObjectList children = item ? item->children() : QObjectList();
    return std::any_of(children.cbegin(), children.cend(), [](const QObject *child) {
        return child->metaObject()->className() == QByteArrayView("QQuickAccessibleAttached");
    });
}
