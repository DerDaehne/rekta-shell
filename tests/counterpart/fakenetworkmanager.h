#pragma once

#include <QDBusConnection>
#include <QObject>
#include <QProcess>
#include <QStringList>
#include <QtQml/qqmlregistration.h>

// A stand-in for NetworkManager's active connections, written against QtDBus alone: while running it owns
// org.freedesktop.NetworkManager on the session bus of the test, answers the reads of ActiveConnections and of each
// connection's properties, and sends PropertiesChanged. It records the reads and, once watchMatches() ran, the match rules
// other connections hold on a connection's object.
class FakeNetworkManager : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Drops the name when false, as when NetworkManager is not running; takes it again when true.
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged FINAL)

public:
    explicit FakeNetworkManager(QObject *parent = nullptr);
    ~FakeNetworkManager() override;

    // Appends an active connection, with NetworkManager's type string and NMActiveConnectionState, and tells the list
    // changed; returns its object path.
    Q_INVOKABLE QString addConnection(const QString &id, const QString &type, bool vpn, uint state);
    // Takes it off the list and tells the list changed.
    Q_INVOKABLE void removeConnection(const QString &path);
    // Tells that its State changed.
    Q_INVOKABLE void setState(const QString &path, uint state);
    // Tells that a property other than its State changed; on the manager's path, other than ActiveConnections.
    Q_INVOKABLE void changeOther(const QString &path);
    // As addConnection, but the properties are sent exactly as given, of whatever type.
    Q_INVOKABLE QString addRawConnection(const QVariantMap &properties);
    // The manager answers the read of ActiveConnections with this value as it is, of whatever type, until it is null.
    Q_INVOKABLE void answerActiveConnectionsWith(const QVariant &value);
    // Sends PropertiesChanged from path with these arguments as they are.
    Q_INVOKABLE void announceRaw(const QString &path, const QVariantList &arguments);
    // The reads (Get and GetAll) that reached an object whose path starts with prefix, since forgetCalls().
    Q_INVOKABLE int readsAt(const QString &prefix) const;
    Q_INVOKABLE void forgetCalls();
    // Starts dbus-monitor on the bus and returns once it hears.
    Q_INVOKABLE void watchMatches();
    // How many calls to NetworkManager's name the bus carried since watchMatches(), also those nobody answered.
    Q_INVOKABLE int callsToManager();
    // Whether the item has an attached Accessible object, which makes it a node of the accessibility tree of its own.
    Q_INVOKABLE bool hasAccessibleAttached(QObject *item) const;
    // Answers every read of ActiveConnections with an error while true.
    Q_INVOKABLE void failReads(bool fail);
    // The match rules on a connection's object that were added and not removed since watchMatches().
    Q_INVOKABLE int connectionMatches();

    bool running() const
    {
        return m_running;
    }
    void setRunning(bool running);

    QStringList paths() const;
    // The properties of a connection's Active interface, empty without such a connection.
    QVariantMap properties(const QString &path) const;
    QVariant activeConnectionsAnswer() const;
    bool failsReads() const
    {
        return m_failReads;
    }
    void recordRead(const QString &path);

Q_SIGNALS:
    void runningChanged();

private:
    struct Connection {
        QString path;
        QVariantMap properties;
    };
    void announce(const QString &path, const QString &interfaceName, const QVariantMap &changed);
    void readMonitor();

    QDBusConnection m_connection;
    QList<Connection> m_connections;
    QStringList m_reads;
    QProcess *m_monitor = nullptr;
    QByteArray m_monitorOutput;
    int m_pendingMatchChange = 0;
    int m_connectionMatches = 0;
    int m_callsToManager = 0;
    bool m_failReads = false;
    bool m_monitorJoined = false;
    QVariant m_activeConnectionsAnswer;
    int m_lastNumber = 0;
    bool m_running = false;
};
