#pragma once

#include <QByteArray>
#include <QMap>
#include <QString>
#include <QStringList>

#include <atomic>
#include <chrono>
#include <functional>
#include <mutex>
#include <optional>
#include <thread>
#include <vector>

struct wl_callback;
struct wl_display;
struct wl_registry;
struct wl_seat;
struct ext_data_control_device_v1;
struct ext_data_control_manager_v1;
struct ext_data_control_offer_v1;
struct ext_data_control_source_v1;

using Contents = QMap<QString, QByteArray>;

// A client of ext_data_control_v1 on a Wayland connection and a thread of its own, which blocks in poll and never
// wakes without an event. It reads the selection under limits, never one that carries the password manager hint, and
// never the primary selection. The handlers run on that thread.
class DataControl
{
public:
    struct Limits {
        qint64 textBytes;
        qint64 imageBytes;
        int timeoutMilliseconds;
    };
    struct Handlers {
        std::function<void(bool available, QString reason)> availability;
        std::function<void(QStringList types, bool sensitive)> offered;
        std::function<void(QStringList types, Contents contents)> copied;
        std::function<void(QString reason)> discarded;
        std::function<void()> own;
        std::function<void()> cleared;
    };

    DataControl(Handlers handlers, Limits limits);
    ~DataControl();

    void setLimits(Limits limits);
    void setSelection(Contents contents);
    void clearSelection();

private:
    struct Listeners;
    struct Offer {
        ext_data_control_offer_v1 *proxy;
        QStringList types;
    };
    using Clock = std::chrono::steady_clock;
    struct Read {
        Offer *offer;
        QStringList types;
        QStringList wanted;
        qsizetype next = 0;
        int fd = -1;
        QByteArray buffer;
        Contents done;
        Clock::time_point deadline;
    };
    struct Write {
        int fd;
        QByteArray data;
        qsizetype sent = 0;
        Clock::time_point deadline;
    };

    void post(std::function<void()> command);
    void run();
    bool connectDisplay();
    bool pollOnce();
    void runCommands();
    int timeoutMilliseconds() const;
    bool lost(const QString &reason);

    void onSynced();
    void onBound();
    void onSelection(ext_data_control_offer_v1 *proxy);
    void onSend(ext_data_control_source_v1 *source, const QString &type, int fd);
    void onCancelled(ext_data_control_source_v1 *source);
    void discardOffer(Offer *offer);

    void beginRead(Offer *offer);
    bool startNextType();
    void readReady();
    void finishType();
    void endRead(const QString &discardReason);
    void abortRead();
    qint64 limitFor(const QString &type) const;

    void writeReady(int fd);
    void expire();
    void publish(Contents contents);
    void withdraw();
    void destroySource();
    void teardown();

    Handlers m_handlers;
    std::atomic<qint64> m_textBytes;
    std::atomic<qint64> m_imageBytes;
    std::atomic<int> m_timeout;

    std::mutex m_lock;
    std::vector<std::function<void()>> m_commands;
    int m_wake = -1;
    std::thread m_thread;

    bool m_running = true;
    wl_display *m_display = nullptr;
    wl_registry *m_registry = nullptr;
    wl_callback *m_sync = nullptr;
    // False until the compositor has told what the clipboard held before; that is never read.
    bool m_bound = false;
    wl_seat *m_seat = nullptr;
    ext_data_control_manager_v1 *m_manager = nullptr;
    ext_data_control_device_v1 *m_device = nullptr;
    ext_data_control_source_v1 *m_source = nullptr;
    Contents m_own;
    std::optional<Read> m_read;
    std::vector<Write> m_writes;
};
