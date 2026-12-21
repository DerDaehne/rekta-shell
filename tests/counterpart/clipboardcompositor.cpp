#include "clipboardcompositor.h"

#include "ext-data-control-v1-server-protocol.h"

#include <QSocketNotifier>

#include <wayland-server.h>

#include <algorithm>
#include <csignal>
#include <functional>
#include <poll.h>
#include <thread>
#include <unistd.h>

struct ClipboardCompositor::Offered {
    ClipboardCompositor *owner;
    QStringList types;
    QMap<QString, QByteArray> data;
    // The client's source this offer stands for, when the offer is the client's own selection.
    wl_resource *source = nullptr;
};

namespace
{
struct SourceTypes {
    QStringList types;
};

// Runs a handler once, when the resource goes away, however it does.
struct DestroyWatch : wl_listener {
    std::function<void()> handler;
    explicit DestroyWatch(std::function<void()> handler)
        : handler(std::move(handler))
    {
        notify = [](wl_listener *listener, void *) {
            auto *watch = static_cast<DestroyWatch *>(listener);
            watch->handler();
            delete watch;
        };
    }
};

void onDestroy(wl_resource *resource, std::function<void()> handler)
{
    wl_resource_add_destroy_listener(resource, new DestroyWatch(std::move(handler)));
}

void writeAll(int fd, QByteArray data)
{
    qsizetype sent = 0;
    while (sent < data.size()) {
        const ssize_t count = write(fd, data.constData() + sent, data.size() - sent);
        if (count <= 0)
            break;
        sent += count;
    }
    close(fd);
}
} // namespace

struct ClipboardCompositor::Listeners {
    static ClipboardCompositor *self(void *data)
    {
        return static_cast<ClipboardCompositor *>(data);
    }

    static void bindSeat(wl_client *client, void *data, uint32_t version, uint32_t id)
    {
        static const struct wl_seat_interface seatImpl{};
        wl_resource *seat = wl_resource_create(client, &wl_seat_interface, int(version), id);
        wl_resource_set_implementation(seat, &seatImpl, data, nullptr);
    }

    static void bindManager(wl_client *client, void *data, uint32_t version, uint32_t id)
    {
        static const struct ext_data_control_manager_v1_interface managerImpl{
            .create_data_source = createSource,
            .get_data_device = getDevice,
            .destroy = destroyResource,
        };
        wl_resource *manager = wl_resource_create(client, &ext_data_control_manager_v1_interface, int(version), id);
        wl_resource_set_implementation(manager, &managerImpl, data, nullptr);
    }

    static void destroyResource(wl_client *, wl_resource *resource)
    {
        wl_resource_destroy(resource);
    }

    static void createSource(wl_client *client, wl_resource *manager, uint32_t id)
    {
        static const struct ext_data_control_source_v1_interface sourceImpl{.offer = offer, .destroy = destroyResource};
        wl_resource *source = wl_resource_create(client, &ext_data_control_source_v1_interface, 1, id);
        ClipboardCompositor *owner = self(wl_resource_get_user_data(manager));
        wl_resource_set_implementation(source, &sourceImpl, new SourceTypes, [](wl_resource *resource) {
            delete static_cast<SourceTypes *>(wl_resource_get_user_data(resource));
        });
        onDestroy(source, [owner, source] { owner->removeSource(source); });
    }

    static void offer(wl_client *, wl_resource *source, const char *type)
    {
        static_cast<SourceTypes *>(wl_resource_get_user_data(source))->types.append(QString::fromUtf8(type));
    }

    static void getDevice(wl_client *client, wl_resource *manager, uint32_t id, wl_resource *)
    {
        static const struct ext_data_control_device_v1_interface deviceImpl{
            .set_selection = setSelection,
            .destroy = destroyResource,
            .set_primary_selection = [](wl_client *, wl_resource *, wl_resource *) {},
        };
        ClipboardCompositor *owner = self(wl_resource_get_user_data(manager));
        wl_resource *device = wl_resource_create(client, &ext_data_control_device_v1_interface, 1, id);
        wl_resource_set_implementation(device, &deviceImpl, owner, nullptr);
        onDestroy(device, [owner, device] { owner->removeDevice(device); });
        owner->m_devices.push_back(device);
        if (owner->m_standing)
            owner->announceTo(device, *owner->m_standing, false);
        else
            ext_data_control_device_v1_send_selection(device, nullptr);
        ext_data_control_device_v1_send_primary_selection(device, nullptr);
        emit owner->devicesChanged();
    }

    static void setSelection(wl_client *, wl_resource *device, wl_resource *source)
    {
        self(wl_resource_get_user_data(device))->clientSelection(source);
    }

    static void receive(wl_client *, wl_resource *offer, const char *type, int fd)
    {
        auto *offered = static_cast<Offered *>(wl_resource_get_user_data(offer));
        offered->owner->received(offered, type, fd);
    }

    static const struct ext_data_control_offer_v1_interface *offerImpl()
    {
        static const struct ext_data_control_offer_v1_interface impl{.receive = receive, .destroy = destroyResource};
        return &impl;
    }
};

ClipboardCompositor::ClipboardCompositor(QObject *parent)
    : QObject(parent)
{
}

ClipboardCompositor::~ClipboardCompositor()
{
    stop();
}

bool ClipboardCompositor::start()
{
    if (!m_runtime.isValid())
        return false;
    // A client that stops reading must fail our write, not end the test.
    signal(SIGPIPE, SIG_IGN);
    m_receives = 0;
    qputenv("XDG_RUNTIME_DIR", m_runtime.path().toLocal8Bit());
    qputenv("WAYLAND_DISPLAY", "rekta-clipboard-test");
    m_display = wl_display_create();
    if (wl_display_add_socket(m_display, "rekta-clipboard-test") != 0)
        return false;
    m_seatGlobal = wl_global_create(m_display, &wl_seat_interface, 1, this, Listeners::bindSeat);
    if (m_offersManager)
        m_managerGlobal = wl_global_create(m_display, &ext_data_control_manager_v1_interface, 1, this, Listeners::bindManager);
    m_notifier = std::make_unique<QSocketNotifier>(wl_event_loop_get_fd(wl_display_get_event_loop(m_display)), QSocketNotifier::Read);
    connect(m_notifier.get(), &QSocketNotifier::activated, this, &ClipboardCompositor::dispatch);
    return true;
}

void ClipboardCompositor::stop()
{
    m_notifier.reset();
    if (m_display) {
        wl_display_destroy_clients(m_display);
        wl_display_destroy(m_display);
    }
    m_display = nullptr;
    m_devices.clear();
    m_standing.reset();
    m_clientSource = nullptr;
    for (int fd : m_held)
        close(fd);
    m_held.clear();
}

void ClipboardCompositor::dispatch()
{
    wl_event_loop_dispatch(wl_display_get_event_loop(m_display), 0);
    wl_display_flush_clients(m_display);
}

void ClipboardCompositor::announceTo(wl_resource *device, const Offered &offered, bool primary)
{
    wl_resource *offer = wl_resource_create(wl_resource_get_client(device), &ext_data_control_offer_v1_interface, 1, 0);
    wl_resource_set_implementation(offer, Listeners::offerImpl(), new Offered(offered), [](wl_resource *resource) {
        delete static_cast<Offered *>(wl_resource_get_user_data(resource));
    });
    ext_data_control_device_v1_send_data_offer(device, offer);
    for (const QString &type : offered.types)
        ext_data_control_offer_v1_send_offer(offer, type.toUtf8().constData());
    if (primary)
        ext_data_control_device_v1_send_primary_selection(device, offer);
    else
        ext_data_control_device_v1_send_selection(device, offer);
}

void ClipboardCompositor::announce(const Offered &offered, bool primary)
{
    for (wl_resource *device : m_devices)
        announceTo(device, offered, primary);
    wl_display_flush_clients(m_display);
}

void ClipboardCompositor::copy(const QStringList &types, const QVariantMap &data, bool primary)
{
    Offered offered{this, types, {}, nullptr};
    for (auto it = data.cbegin(); it != data.cend(); ++it)
        offered.data.insert(it.key(), it.value().toByteArray());
    if (!primary)
        m_standing = std::make_unique<Offered>(offered);
    announce(offered, primary);
}

void ClipboardCompositor::clear()
{
    m_standing.reset();
    for (wl_resource *device : m_devices)
        ext_data_control_device_v1_send_selection(device, nullptr);
    wl_display_flush_clients(m_display);
}

void ClipboardCompositor::received(Offered *offered, const char *type, int fd)
{
    ++m_receives;
    emit receivesChanged();
    if (offered->source) {
        ext_data_control_source_v1_send_send(offered->source, type, fd);
        wl_display_flush_clients(m_display);
        close(fd);
    } else if (m_silent) {
        m_held.push_back(fd);
    } else {
        std::thread(writeAll, fd, offered->data.value(QString::fromUtf8(type))).detach();
    }
}

void ClipboardCompositor::clientSelection(wl_resource *source)
{
    if (m_clientSource && m_clientSource != source)
        ext_data_control_source_v1_send_cancelled(m_clientSource);
    m_clientSource = source;
    m_standing.reset();
    m_clientTypes = source ? static_cast<SourceTypes *>(wl_resource_get_user_data(source))->types : QStringList();
    emit clientTypesChanged();
    if (!source)
        return clear();
    announce(Offered{this, m_clientTypes, {}, source}, false);
}

void ClipboardCompositor::removeDevice(wl_resource *device)
{
    m_devices.erase(std::remove(m_devices.begin(), m_devices.end(), device), m_devices.end());
    emit devicesChanged();
}

void ClipboardCompositor::removeSource(wl_resource *source)
{
    if (source != m_clientSource)
        return;
    m_clientSource = nullptr;
    m_clientTypes.clear();
    emit clientTypesChanged();
    clear();
}

QByteArray ClipboardCompositor::paste(const QString &type)
{
    return pasteAfter(type, 0);
}

QByteArray ClipboardCompositor::pasteAfter(const QString &type, int milliseconds)
{
    int pipes[2];
    if (!m_clientSource || pipe(pipes) != 0)
        return {};
    ext_data_control_source_v1_send_send(m_clientSource, type.toUtf8().constData(), pipes[1]);
    wl_display_flush_clients(m_display);
    close(pipes[1]);
    usleep(milliseconds * 1000);
    QByteArray bytes;
    char chunk[4096];
    pollfd waiting{pipes[0], POLLIN, 0};
    while (poll(&waiting, 1, 2000) > 0) {
        const ssize_t count = read(pipes[0], chunk, sizeof chunk);
        if (count <= 0)
            break;
        bytes.append(chunk, count);
    }
    close(pipes[0]);
    return bytes;
}
