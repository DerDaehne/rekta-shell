#pragma once

#include <QDBusConnection>
#include <QHash>
#include <QStringList>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

// A stand-in for ksystemstats, written against QtDBus alone: while running it owns org.kde.ksystemstats1, answers the
// sensors it was given the way the daemon does, records who subscribes and sends the values it is told to.
class FakeSystemStats : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Gives the name up when false, as when the daemon is not running; takes it again when true.
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged FINAL)
    // The sensors that are subscribed now.
    Q_PROPERTY(QStringList subscribed READ subscribed NOTIFY subscribedChanged FINAL)

public:
    explicit FakeSystemStats(QObject *parent = nullptr);
    ~FakeSystemStats() override;

    // Makes a sensor known: its name, its unit (the daemon's number, 1000 is degrees Celsius, 1002 percent) and range.
    Q_INVOKABLE void addSensor(const QString &id, const QString &name, int unit, double minimum, double maximum);
    Q_INVOKABLE void removeSensor(const QString &id);
    // Sends the value as a newSensorData signal, whether anybody subscribed or not; sensorData() answers it afterwards.
    Q_INVOKABLE void send(const QString &id, double value);
    // How many subscribe and unsubscribe calls arrived, per sensor id, since the last forget().
    Q_INVOKABLE int subscribeCalls(const QString &id) const;
    Q_INVOKABLE int unsubscribeCalls(const QString &id) const;
    // How many times the current value of a sensor was asked for, since the last forget().
    Q_INVOKABLE int dataCalls(const QString &id) const;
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

    void handleSubscribe(const QStringList &ids);
    void handleUnsubscribe(const QStringList &ids);
    void handleData(const QStringList &ids);

    struct Sensor {
        QString name;
        int unit;
        double minimum;
        double maximum;
        QVariant value = 0;
    };
    const QHash<QString, Sensor> &sensors() const
    {
        return m_sensors;
    }

Q_SIGNALS:
    void runningChanged();
    void subscribedChanged();

private:
    QDBusConnection m_connection;
    QHash<QString, Sensor> m_sensors;
    QStringList m_subscribed;
    QHash<QString, int> m_subscribeCalls;
    QHash<QString, int> m_unsubscribeCalls;
    QHash<QString, int> m_dataCalls;
    bool m_running = false;
};
