#include "datacontrol.h"

#include "ext-data-control-v1-client-protocol.h"

#include <wayland-client.h>

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <sys/eventfd.h>
#include <unistd.h>

using namespace Qt::StringLiterals;

namespace
{

constexpr auto passwordHint = "x-kde-passwordManagerHint"_L1;
// Offered beside the stored types by our own selection, so that it is never taken for a copy of another program.
constexpr auto ownMarker = "application/x-rekta-shell-clipboard"_L1;
constexpr qsizetype chunkBytes = 64 * 1024;

void setNonBlocking(int fd)
{
    fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
}

// The types the history keeps, in the order it reads them: text, HTML, a list of files, the first picture.
QStringList wantedTypes(const QStringList &types)
{
    QStringList wanted;
    for (const QString &text : {u"text/plain;charset=utf-8"_s, u"text/plain"_s}) {
        if (types.contains(text)) {
            wanted.append(text);
            break;
        }
    }
    for (const QString &type : {u"text/html"_s, u"text/uri-list"_s}) {
        if (types.contains(type))
            wanted.append(type);
    }
    const auto picture = std::find_if(types.begin(), types.end(), [](const QString &type) { return type.startsWith("image/"_L1); });
    if (picture != types.end())
        wanted.append(*picture);
    return wanted;
}

} // namespace

struct DataControl::Listeners {
    static DataControl *self(void *data)
    {
        return static_cast<DataControl *>(data);
    }

    static void global(void *data, wl_registry *registry, uint32_t name, const char *interface, uint32_t)
    {
        DataControl *control = self(data);
        const QLatin1StringView which(interface);
        if (which == "wl_seat"_L1 && !control->m_seat)
            control->m_seat = static_cast<wl_seat *>(wl_registry_bind(registry, name, &wl_seat_interface, 1));
        else if (which == "ext_data_control_manager_v1"_L1)
            control->m_manager = static_cast<ext_data_control_manager_v1 *>(
                wl_registry_bind(registry, name, &ext_data_control_manager_v1_interface, 1));
    }
    static void globalRemove(void *, wl_registry *, uint32_t)
    {
    }
    static void synced(void *data, wl_callback *, uint32_t)
    {
        self(data)->onSynced();
    }

    static void bound(void *data, wl_callback *, uint32_t)
    {
        self(data)->onBound();
    }

    static void dataOffer(void *, ext_data_control_device_v1 *, ext_data_control_offer_v1 *proxy)
    {
        static const ext_data_control_offer_v1_listener offerListener{.offer = offerType};
        ext_data_control_offer_v1_add_listener(proxy, &offerListener, new Offer{proxy, {}});
    }
    static void offerType(void *data, ext_data_control_offer_v1 *, const char *type)
    {
        static_cast<Offer *>(data)->types.append(QString::fromUtf8(type));
    }
    static void selection(void *data, ext_data_control_device_v1 *, ext_data_control_offer_v1 *proxy)
    {
        self(data)->onSelection(proxy);
    }
    static void primarySelection(void *, ext_data_control_device_v1 *, ext_data_control_offer_v1 *proxy)
    {
        if (!proxy)
            return;
        delete static_cast<Offer *>(ext_data_control_offer_v1_get_user_data(proxy));
        ext_data_control_offer_v1_destroy(proxy);
    }
    static void finished(void *data, ext_data_control_device_v1 *)
    {
        self(data)->lost(u"The compositor ended the clipboard device."_s);
    }

    static void send(void *data, ext_data_control_source_v1 *source, const char *type, int fd)
    {
        self(data)->onSend(source, QString::fromUtf8(type), fd);
    }
    static void cancelled(void *data, ext_data_control_source_v1 *source)
    {
        self(data)->onCancelled(source);
    }
};

DataControl::DataControl(Handlers handlers, Limits limits)
    : m_handlers(std::move(handlers))
    , m_textBytes(limits.textBytes)
    , m_imageBytes(limits.imageBytes)
    , m_timeout(limits.timeoutMilliseconds)
    , m_wake(eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK))
{
    m_thread = std::thread([this] { run(); });
}

DataControl::~DataControl()
{
    post([this] { m_running = false; });
    m_thread.join();
    close(m_wake);
}

void DataControl::setLimits(Limits limits)
{
    m_textBytes = limits.textBytes;
    m_imageBytes = limits.imageBytes;
    m_timeout = limits.timeoutMilliseconds;
}

void DataControl::setSelection(Contents contents)
{
    post([this, contents = std::move(contents)]() mutable { publish(std::move(contents)); });
}

void DataControl::clearSelection()
{
    post([this] { withdraw(); });
}

void DataControl::post(std::function<void()> command)
{
    {
        std::lock_guard lock(m_lock);
        m_commands.push_back(std::move(command));
    }
    eventfd_write(m_wake, 1);
}

void DataControl::run()
{
    pthread_setname_np(pthread_self(), "rekta-clipboard");
    // A reader that closed its end must fail a write with EPIPE, not end the process.
    sigset_t pipeSignal;
    sigemptyset(&pipeSignal);
    sigaddset(&pipeSignal, SIGPIPE);
    pthread_sigmask(SIG_BLOCK, &pipeSignal, nullptr);

    if (connectDisplay()) {
        while (m_running && pollOnce()) {
        }
    }
    teardown();
}

bool DataControl::connectDisplay()
{
    m_display = wl_display_connect(nullptr);
    if (!m_display) {
        m_handlers.availability(false, u"No Wayland display is reachable."_s);
        return false;
    }
    static const wl_registry_listener registryListener{.global = Listeners::global, .global_remove = Listeners::globalRemove};
    static const wl_callback_listener syncListener{.done = Listeners::synced};
    m_registry = wl_display_get_registry(m_display);
    wl_registry_add_listener(m_registry, &registryListener, this);
    m_sync = wl_display_sync(m_display);
    wl_callback_add_listener(m_sync, &syncListener, this);
    return true;
}

void DataControl::onSynced()
{
    wl_callback_destroy(m_sync);
    m_sync = nullptr;
    if (!m_manager || !m_seat) {
        lost(u"The compositor does not offer ext_data_control_manager_v1, so copies cannot be seen."_s);
        return;
    }
    static const ext_data_control_device_v1_listener deviceListener{
        .data_offer = Listeners::dataOffer,
        .selection = Listeners::selection,
        .finished = Listeners::finished,
        .primary_selection = Listeners::primarySelection,
    };
    m_device = ext_data_control_manager_v1_get_data_device(m_manager, m_seat);
    ext_data_control_device_v1_add_listener(m_device, &deviceListener, this);
    static const wl_callback_listener boundListener{.done = Listeners::bound};
    m_sync = wl_display_sync(m_display);
    wl_callback_add_listener(m_sync, &boundListener, this);
}

void DataControl::onBound()
{
    wl_callback_destroy(m_sync);
    m_sync = nullptr;
    m_bound = true;
    m_handlers.availability(true, {});
}

bool DataControl::lost(const QString &reason)
{
    m_handlers.availability(false, reason);
    m_running = false;
    return false;
}

bool DataControl::pollOnce()
{
    while (wl_display_prepare_read(m_display) != 0)
        wl_display_dispatch_pending(m_display);
    const bool flushed = wl_display_flush(m_display) >= 0;
    if (!flushed && errno != EAGAIN) {
        wl_display_cancel_read(m_display);
        return lost(u"The connection to the compositor failed."_s);
    }

    std::vector<pollfd> fds{{wl_display_get_fd(m_display), short(POLLIN | (flushed ? 0 : POLLOUT)), 0}, {m_wake, POLLIN, 0}};
    if (m_read && m_read->fd >= 0)
        fds.push_back({m_read->fd, POLLIN, 0});
    for (const Write &write : m_writes)
        fds.push_back({write.fd, POLLOUT, 0});

    const int ready = poll(fds.data(), fds.size(), timeoutMilliseconds());
    const bool displayReady = ready > 0 && (fds[0].revents & (POLLIN | POLLERR | POLLHUP));
    if (!displayReady)
        wl_display_cancel_read(m_display);
    else if (wl_display_read_events(m_display) < 0)
        return lost(u"The connection to the compositor failed."_s);
    if (wl_display_dispatch_pending(m_display) < 0)
        return lost(u"The connection to the compositor failed."_s);

    if (ready > 0 && (fds[1].revents & POLLIN))
        runCommands();
    for (size_t i = 2; i < fds.size() && ready > 0; ++i) {
        if (!fds[i].revents)
            continue;
        if (m_read && m_read->fd == fds[i].fd)
            readReady();
        else
            writeReady(fds[i].fd);
    }
    expire();
    return m_running;
}

void DataControl::runCommands()
{
    eventfd_t count;
    eventfd_read(m_wake, &count);
    std::vector<std::function<void()>> commands;
    {
        std::lock_guard lock(m_lock);
        commands.swap(m_commands);
    }
    for (auto &command : commands)
        command();
}

int DataControl::timeoutMilliseconds() const
{
    std::optional<Clock::time_point> next;
    if (m_read)
        next = m_read->deadline;
    for (const Write &write : m_writes) {
        if (!next || write.deadline < *next)
            next = write.deadline;
    }
    if (!next)
        return -1;
    const auto left = std::chrono::ceil<std::chrono::milliseconds>(*next - Clock::now());
    return int(std::max<qint64>(left.count(), 0));
}

void DataControl::onSelection(ext_data_control_offer_v1 *proxy)
{
    abortRead();
    if (!proxy) {
        if (m_bound)
            m_handlers.cleared();
        return;
    }
    Offer *offer = static_cast<Offer *>(ext_data_control_offer_v1_get_user_data(proxy));
    if (!m_bound) {
        discardOffer(offer);
        return;
    }
    if (offer->types.contains(ownMarker)) {
        discardOffer(offer);
        m_handlers.own();
        return;
    }
    const bool sensitive = offer->types.contains(passwordHint);
    m_handlers.offered(offer->types, sensitive);
    if (sensitive) {
        discardOffer(offer);
        return;
    }
    beginRead(offer);
}

void DataControl::discardOffer(Offer *offer)
{
    ext_data_control_offer_v1_destroy(offer->proxy);
    delete offer;
}

void DataControl::beginRead(Offer *offer)
{
    const QStringList wanted = wantedTypes(offer->types);
    if (wanted.isEmpty()) {
        m_handlers.discarded(u"unsupported"_s);
        discardOffer(offer);
        return;
    }
    const auto timeout = std::chrono::milliseconds(m_timeout.load());
    m_read = Read{.offer = offer, .types = offer->types, .wanted = wanted, .deadline = Clock::now() + timeout};
    if (!startNextType())
        endRead(u"failed"_s);
}

bool DataControl::startNextType()
{
    int pipes[2];
    if (pipe2(pipes, O_CLOEXEC) != 0)
        return false;
    setNonBlocking(pipes[0]);
    m_read->fd = pipes[0];
    m_read->buffer.clear();
    const QByteArray type = m_read->wanted.at(m_read->next).toUtf8();
    ext_data_control_offer_v1_receive(m_read->offer->proxy, type.constData(), pipes[1]);
    close(pipes[1]);
    return true;
}

qint64 DataControl::limitFor(const QString &type) const
{
    return type.startsWith("image/"_L1) ? m_imageBytes.load() : m_textBytes.load();
}

void DataControl::readReady()
{
    const QString type = m_read->wanted.at(m_read->next);
    const qint64 limit = limitFor(type);
    char chunk[chunkBytes];
    for (;;) {
        const ssize_t count = read(m_read->fd, chunk, sizeof chunk);
        if (count > 0) {
            m_read->buffer.append(chunk, count);
            if (m_read->buffer.size() > limit)
                return endRead(u"too-large"_s);
            continue;
        }
        if (count == 0)
            return finishType();
        if (errno == EINTR)
            continue;
        if (errno != EAGAIN)
            return endRead(u"failed"_s);
        return;
    }
}

void DataControl::finishType()
{
    close(m_read->fd);
    m_read->fd = -1;
    m_read->done.insert(m_read->wanted.at(m_read->next), std::move(m_read->buffer));
    if (++m_read->next < m_read->wanted.size() && startNextType())
        return;
    if (m_read->next < m_read->wanted.size())
        return endRead(u"failed"_s);
    Read finished = std::move(*m_read);
    m_read.reset();
    discardOffer(finished.offer);
    m_handlers.copied(finished.types, std::move(finished.done));
}

void DataControl::endRead(const QString &discardReason)
{
    abortRead();
    m_handlers.discarded(discardReason);
}

void DataControl::abortRead()
{
    if (!m_read)
        return;
    if (m_read->fd >= 0)
        close(m_read->fd);
    discardOffer(m_read->offer);
    m_read.reset();
}

void DataControl::expire()
{
    const auto now = Clock::now();
    if (m_read && now >= m_read->deadline)
        endRead(u"timeout"_s);
    for (auto it = m_writes.begin(); it != m_writes.end();) {
        if (now < it->deadline) {
            ++it;
            continue;
        }
        close(it->fd);
        it = m_writes.erase(it);
    }
}

void DataControl::publish(Contents contents)
{
    if (!m_device)
        return;
    static const ext_data_control_source_v1_listener sourceListener{.send = Listeners::send, .cancelled = Listeners::cancelled};
    // The new selection replaces the old source before that is destroyed; destroying it first would clear the selection.
    ext_data_control_source_v1 *previous = m_source;
    m_own = std::move(contents);
    m_source = ext_data_control_manager_v1_create_data_source(m_manager);
    ext_data_control_source_v1_add_listener(m_source, &sourceListener, this);
    for (auto it = m_own.cbegin(); it != m_own.cend(); ++it)
        ext_data_control_source_v1_offer(m_source, it.key().toUtf8().constData());
    ext_data_control_source_v1_offer(m_source, ownMarker.data());
    ext_data_control_device_v1_set_selection(m_device, m_source);
    if (previous)
        ext_data_control_source_v1_destroy(previous);
}

void DataControl::withdraw()
{
    if (!m_device)
        return;
    ext_data_control_device_v1_set_selection(m_device, nullptr);
    destroySource();
}

void DataControl::destroySource()
{
    if (m_source)
        ext_data_control_source_v1_destroy(m_source);
    m_source = nullptr;
    m_own.clear();
}

void DataControl::onSend(ext_data_control_source_v1 *source, const QString &type, int fd)
{
    if (source != m_source || !m_own.contains(type)) {
        close(fd);
        return;
    }
    setNonBlocking(fd);
    const auto timeout = std::chrono::milliseconds(m_timeout.load());
    m_writes.push_back(Write{.fd = fd, .data = m_own.value(type), .deadline = Clock::now() + timeout});
}

void DataControl::onCancelled(ext_data_control_source_v1 *source)
{
    if (source == m_source)
        destroySource();
}

void DataControl::writeReady(int fd)
{
    const auto it = std::find_if(m_writes.begin(), m_writes.end(), [fd](const Write &write) { return write.fd == fd; });
    if (it == m_writes.end())
        return;
    const ssize_t count = write(fd, it->data.constData() + it->sent, it->data.size() - it->sent);
    if (count > 0)
        it->sent += count;
    const bool failed = count < 0 && errno != EAGAIN && errno != EINTR;
    if (!failed && it->sent < it->data.size())
        return;
    close(fd);
    m_writes.erase(it);
}

void DataControl::teardown()
{
    abortRead();
    for (const Write &write : m_writes)
        close(write.fd);
    m_writes.clear();
    destroySource();
    if (m_device)
        ext_data_control_device_v1_destroy(m_device);
    if (m_manager)
        ext_data_control_manager_v1_destroy(m_manager);
    if (m_seat)
        wl_seat_destroy(m_seat);
    if (m_sync)
        wl_callback_destroy(m_sync);
    if (m_registry)
        wl_registry_destroy(m_registry);
    if (m_display) {
        wl_display_flush(m_display);
        wl_display_disconnect(m_display);
    }
}
