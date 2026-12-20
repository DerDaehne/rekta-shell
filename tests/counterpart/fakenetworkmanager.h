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
    // Tells that a property other than its State changed.
    Q_INVOKABLE void changeOther(const QString &path);
    // The reads (Get and GetAll) that reached an object whose path starts with prefix, since forgetCalls().
    Q_INVOKABLE int readsAt(const QString &prefix) const;
    Q_INVOKABLE void forgetCalls();
    // Starts dbus-monitor on the bus and returns once it hears.
    Q_INVOKABLE void watchMatches();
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
    void recordRead(const QString &path);

Q_SIGNALS:
    void runningChanged();

private:
    struct Connection {
        QString path;
        QString id;
        QString type;
        bool vpn;
        uint state;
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
    bool m_monitorJoined = false;
    int m_lastNumber = 0;
    bool m_running = false;
};
