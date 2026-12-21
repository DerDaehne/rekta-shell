#pragma once

#include <QByteArray>
#include <QMap>
#include <QObject>
#include <QStringList>
#include <QTemporaryDir>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#include <memory>
#include <vector>

class QSocketNotifier;
struct wl_display;
struct wl_global;
struct wl_resource;

// A compositor that speaks only what the clipboard history needs: a seat and ext_data_control_v1, on a socket of its own
// that it puts into the environment of the process. A test makes another program copy with copy(), and sees what the
// client read, set and never asked for.
class ClipboardCompositor : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // Whether it offers ext_data_control_manager_v1; set before start().
    Q_PROPERTY(bool offersManager MEMBER m_offersManager)
    // Whether a source never answers a receive, and holds the pipe open instead.
    Q_PROPERTY(bool silent MEMBER m_silent)
    // How many receive requests offers have had so far, those of the primary selection and of the client's own included.
    Q_PROPERTY(int receives READ receives NOTIFY receivesChanged FINAL)
    // How many clients hold a data device.
    Q_PROPERTY(int devices READ devices NOTIFY devicesChanged FINAL)
    // The types of the selection the client has set; empty when it has none.
    Q_PROPERTY(QStringList clientTypes READ clientTypes NOTIFY clientTypesChanged FINAL)

public:
    explicit ClipboardCompositor(QObject *parent = nullptr);
    ~ClipboardCompositor() override;

    int receives() const
    {
        return m_receives;
    }
    int devices() const
    {
        return int(m_devices.size());
    }
    QStringList clientTypes() const
    {
        return m_clientTypes;
    }

    // Listens, and puts the socket's directory and name into XDG_RUNTIME_DIR and WAYLAND_DISPLAY. False when it cannot.
    Q_INVOKABLE bool start();
    // Disconnects every client and closes the socket.
    Q_INVOKABLE void stop();
    // Another program sets the selection (or, with primary, the primary selection): these types, data by type.
    Q_INVOKABLE void copy(const QStringList &types, const QVariantMap &data, bool primary = false);
    // The selection has no owner.
    Q_INVOKABLE void clear();
    // Asks the client's own selection for one type, and returns what it wrote; empty when it wrote nothing in two seconds.
    Q_INVOKABLE QByteArray paste(const QString &type);
    // Like paste, but a program that waits this long after asking before it reads.
    Q_INVOKABLE QByteArray pasteAfter(const QString &type, int milliseconds);

signals:
    void receivesChanged();
    void devicesChanged();
    void clientTypesChanged();

private:
    struct Offered;
    struct Listeners;

    void announce(const Offered &offered, bool primary);
    void announceTo(wl_resource *device, const Offered &offered, bool primary);
    void received(Offered *offered, const char *type, int fd);
    void bindSeat(wl_resource *seat);
    void clientSelection(wl_resource *source);
    void removeDevice(wl_resource *device);
    void removeSource(wl_resource *source);
    void dispatch();

    bool m_offersManager = true;
    bool m_silent = false;
    int m_receives = 0;
    QTemporaryDir m_runtime;
    wl_display *m_display = nullptr;
    wl_global *m_seatGlobal = nullptr;
    wl_global *m_managerGlobal = nullptr;
    std::unique_ptr<QSocketNotifier> m_notifier;
    std::vector<wl_resource *> m_devices;
    wl_resource *m_clientSource = nullptr;
    // The program's copy that a device bound later is told of first.
    std::unique_ptr<Offered> m_standing;
    QStringList m_clientTypes;
    std::vector<int> m_held;
};
