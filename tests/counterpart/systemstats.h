#pragma once

#include <QDBusConnection>
#include <QDBusServiceWatcher>
#include <QHash>
#include <QStringList>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

// A stand-in for ksystemstats, written against QtDBus alone: while running it owns org.kde.ksystemstats1, answers the
// sensors it was given the way the daemon does, remembers each client by its bus connection, and sends the values it is
// told to as the daemon does: to the clients that subscribed to the sensor, as a signal addressed to them.
class FakeSystemStats : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Gives the name up when false, as when the daemon is not running; takes it again when true. A daemon that goes
    // forgets its clients.
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged FINAL)
    // The sensors that are subscribed now.
    Q_PROPERTY(QStringList subscribed READ subscribed NOTIFY subscribedChanged FINAL)
    // The bus connections that subscribed and are still there, and how many left since the last forget(): the daemon
    // quits once the last client's connection is gone, and nothing but a closed connection removes a client.
    Q_PROPERTY(int clients READ clients NOTIFY clientsChanged FINAL)
    Q_PROPERTY(int departures READ departures NOTIFY clientsChanged FINAL)
    // Answers subscribe with an error while true, as a daemon that cannot take a client would.
    Q_PROPERTY(bool refusing MEMBER m_refusing FINAL)
    // How many calls of any member arrived since the last forget().
    Q_PROPERTY(int calls READ calls NOTIFY callsChanged FINAL)

public:
    explicit FakeSystemStats(QObject *parent = nullptr);
    ~FakeSystemStats() override;

    // Makes a sensor known: its name, its unit (the daemon's number, 1000 is degrees Celsius, 1002 percent) and range.
    Q_INVOKABLE void addSensor(const QString &id, const QString &name, int unit, double minimum, double maximum);
    Q_INVOKABLE void removeSensor(const QString &id);
    // Sends the value as a newSensorData signal to every client that subscribed to the sensor.
    Q_INVOKABLE void send(const QString &id, double value);
    // Sends one frame of entries (id, value) to every client, whether subscribed or not, the values as they are given:
    // a string, a list or a number, for a reader that must not trust what arrives.
    Q_INVOKABLE void sendRaw(const QVariantList &ids, const QVariantList &values);
    // How many subscribe and unsubscribe calls arrived, per sensor id, since the last forget().
    Q_INVOKABLE int subscribeCalls(const QString &id) const;
    Q_INVOKABLE int unsubscribeCalls(const QString &id) const;
    Q_INVOKABLE void forget();

    bool running() const
    {
        return m_running;
    }
    void setRunning(bool running);
    QStringList subscribed() const
    {
        return m_subscribed;
    }
    int clients() const
    {
        return m_clients.size();
    }
    int departures() const
    {
        return m_departures;
    }
    int calls() const
    {
        return m_calls;
    }

    bool refusing() const
    {
        return m_refusing;
    }
    void handleCall();
    void handleSubscribe(const QString &client, const QStringList &ids);
    void handleUnsubscribe(const QString &client, const QStringList &ids);

    struct Sensor {
        QString name;
        int unit;
        double minimum;
        double maximum;
    };
    const QHash<QString, Sensor> &sensors() const
    {
        return m_sensors;
    }

Q_SIGNALS:
    void runningChanged();
    void subscribedChanged();
    void clientsChanged();
    void callsChanged();

private:
    void clientLeft(const QString &client);
    void refreshSubscribed();

    QDBusConnection m_connection;
    QDBusServiceWatcher m_watcher;
    QHash<QString, Sensor> m_sensors;
    // The sensors each client subscribed to, by the client's unique bus name.
    QHash<QString, QStringList> m_clients;
    QStringList m_subscribed;
    QHash<QString, int> m_subscribeCalls;
    QHash<QString, int> m_unsubscribeCalls;
    int m_departures = 0;
    int m_calls = 0;
    bool m_running = false;
    bool m_refusing = false;
};
