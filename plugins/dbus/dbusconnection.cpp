#include "dbusconnection.h"

#include "marshalling.h"

#include <QCoreApplication>
#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QJSEngine>
#include <QTimer>
#include <QUuid>
#include <QXmlStreamReader>

#include <algorithm>
#include <memory>

using namespace Qt::StringLiterals;

namespace
{

struct Method {
    QString in;
    QString out;
};

struct Interface {
    QHash<QString, Method> methods;
    // The type of each property that can be read, by name.
    QHash<QString, QString> properties;
};

using Interfaces = QHash<QString, Interface>;

const QString propertiesInterface = u"org.freedesktop.DBus.Properties"_s;

// Collects each method's argument types from the elements of introspection XML, in document order.
class InterfaceReader
{
public:
    Interfaces interfaces;

    void read(QStringView element, const QXmlStreamAttributes &attributes)
    {
        if (element == u"annotation")
            return;
        if (element == u"arg") {
            addArgument(attributes);
            return;
        }
        m_method = element == u"method" ? attributes.value(u"name").toString() : QString();
        if (element == u"interface")
            m_interface = attributes.value(u"name").toString();
        if (element == u"property")
            addProperty(attributes);
        if (!m_method.isEmpty())
            interfaces[m_interface].methods.insert(m_method, {});
    }

private:
    void addArgument(const QXmlStreamAttributes &attributes)
    {
        if (m_method.isEmpty())
            return;
        Method &method = interfaces[m_interface].methods[m_method];
        QString &types = attributes.value(u"direction") == u"out" ? method.out : method.in;
        types += attributes.value(u"type");
    }

    void addProperty(const QXmlStreamAttributes &attributes)
    {
        if (attributes.value(u"access").startsWith(u"read"))
            interfaces[m_interface].properties.insert(attributes.value(u"name").toString(), attributes.value(u"type").toString());
    }

    QString m_interface;
    QString m_method;
};

bool hasValidSignatures(const Interface &interface)
{
    const bool methodsValid = std::all_of(interface.methods.cbegin(), interface.methods.cend(), [](const Method &method) {
        return Marshalling::completeTypes(method.in) && Marshalling::completeTypes(method.out);
    });
    return methodsValid && std::all_of(interface.properties.cbegin(), interface.properties.cend(), [](const QString &type) {
        return Marshalling::completeTypes(type).value_or(QStringList()).size() == 1;
    });
}

std::optional<Interfaces> readInterfaces(const QString &xml)
{
    // The interfaces stand side by side, which XML only accepts inside one element.
    QXmlStreamReader xmlReader(u"<node>"_s + xml + u"</node>"_s);
    InterfaceReader reader;
    while (!xmlReader.atEnd()) {
        if (xmlReader.readNext() == QXmlStreamReader::StartElement)
            reader.read(xmlReader.name(), xmlReader.attributes());
    }
    const Interfaces &interfaces = reader.interfaces;
    if (xmlReader.hasError() || !std::all_of(interfaces.cbegin(), interfaces.cend(), hasValidSignatures))
        return std::nullopt;
    return interfaces;
}

// libdbus stops reading while the messages a connection was sent and still holds are larger than 63 MB, and reads on once
// they are freed. QtDBus follows only on its own thread: freed on another one, the connection stays deaf for good.
void freeOnBusThread(const QDBusConnection &bus, const QDBusMessage &message)
{
    // QtDBus holds the message itself until the call that brought it has returned, hence the turn of the event loop.
    // The connection's interface object lives on that thread.
    auto freeThere = [bus, held = std::make_shared<QDBusMessage>(message)]() mutable {
        QMetaObject::invokeMethod(bus.interface(), [last = std::move(held)] {}, Qt::QueuedConnection);
    };
    QMetaObject::invokeMethod(qApp, std::move(freeThere), Qt::QueuedConnection);
}

// An object own() exports. It answers the methods and property reads of its interfaces through the connection's handler
// and leaves introspection and calls without an interface to QtDBus, which cannot read the properties of such an object.
class ExportedObject : public QDBusVirtualObject
{
public:
    ExportedObject(DBusConnection *owner, Interfaces interfaces, QString xml)
        : QDBusVirtualObject(owner)
        , m_owner(owner)
        , m_interfaces(std::move(interfaces))
        , m_xml(std::move(xml))
    {
    }

    QString introspect(const QString &) const override
    {
        return m_xml;
    }

    bool handleMessage(const QDBusMessage &message, const QDBusConnection &connection) override
    {
        freeOnBusThread(connection, message);
        if (message.interface() == propertiesInterface) {
            connection.send(propertyReply(message));
            return true;
        }
        if (message.interface().isEmpty() || message.interface().startsWith(u"org.freedesktop.DBus."))
            return false;
        // A call sent without wanting an answer (NoReply) gets none: the bus would count it as an unrequested reply.
        const std::optional<QDBusMessage> answer = reply(message, connection);
        if (answer && message.isReplyRequired())
            connection.send(*answer);
        return true;
    }

private:
    // Nothing when the handler answers later: it then sends the answer itself.
    std::optional<QDBusMessage> reply(const QDBusMessage &message, const QDBusConnection &connection) const
    {
        const auto interface = m_interfaces.constFind(message.interface());
        if (interface == m_interfaces.cend())
            return message.createErrorReply(QDBusError::UnknownInterface,
                                            u"%1 has no interface %2"_s.arg(message.path(), message.interface()));
        const auto method = interface->methods.constFind(message.member());
        if (method == interface->methods.cend())
            return message.createErrorReply(QDBusError::UnknownMethod,
                                            u"%1 has no method %2"_s.arg(message.interface(), message.member()));
        if (message.signature() != method->in)
            return message.createErrorReply(QDBusError::InvalidArgs,
                                            u"%1 takes (%2), not (%3)"_s.arg(message.member(), method->in, message.signature()));
        const Marshalling::Decoded decoded = Marshalling::decode(message.arguments());
        if (!decoded.error.isEmpty())
            return message.createErrorReply(QDBusError::Failed, decoded.error);
        const auto later = [message, connection](const Marshalling::Encoded &encoded) {
            freeOnBusThread(connection, message);
            if (!message.isReplyRequired())
                return;
            connection.send(encoded.error.isEmpty() ? message.createReply(encoded.arguments)
                                                    : message.createErrorReply(QDBusError::Failed, encoded.error));
        };
        const Marshalling::Encoded encoded = m_owner->ask(message.path(), message.interface(), message.member(),
                                                          decoded.values, method->out, later, message.service());
        if (encoded.deferred)
            return std::nullopt;
        if (!encoded.error.isEmpty())
            return message.createErrorReply(QDBusError::Failed, encoded.error);
        return message.createReply(encoded.arguments);
    }

    QDBusMessage propertyReply(const QDBusMessage &message) const
    {
        const QVariantList args = message.arguments();
        if (message.member() == u"Get" && message.signature() == u"ss")
            return get(message, args[0].toString(), args[1].toString());
        if (message.member() == u"GetAll" && message.signature() == u"s")
            return getAll(message, args[0].toString());
        if (message.member() == u"Set")
            return message.createErrorReply(QDBusError::PropertyReadOnly, u"the properties at %1 are read only"_s.arg(message.path()));
        return message.createErrorReply(QDBusError::UnknownMethod,
                                        u"%1 has no method %2(%3)"_s.arg(propertiesInterface, message.member(), message.signature()));
    }

    QDBusMessage get(const QDBusMessage &message, const QString &interfaceName, const QString &name) const
    {
        const QString type = m_interfaces.value(interfaceName).properties.value(name);
        if (type.isEmpty())
            return message.createErrorReply(QDBusError::UnknownProperty, u"%1 has no property %2"_s.arg(interfaceName, name));
        const Marshalling::Encoded value = askProperty(message.path(), interfaceName, name, type);
        if (!value.error.isEmpty())
            return message.createErrorReply(QDBusError::Failed, value.error);
        return message.createReply(QVariant::fromValue(QDBusVariant(value.arguments.constFirst())));
    }

    Marshalling::Encoded askProperty(const QString &path, const QString &interfaceName, const QString &name, const QString &type) const
    {
        Marshalling::Encoded value = m_owner->ask(path, interfaceName, name, {}, type);
        if (value.error.isEmpty() && value.arguments.size() != 1)
            value.error = u"the handler gave no value for %1"_s.arg(name);
        return value;
    }

    QDBusMessage getAll(const QDBusMessage &message, const QString &interfaceName) const
    {
        const auto interface = m_interfaces.constFind(interfaceName);
        if (interface == m_interfaces.cend())
            return message.createErrorReply(QDBusError::UnknownInterface, u"%1 has no interface %2"_s.arg(message.path(), interfaceName));
        QVariantMap values;
        for (const auto &[name, type] : interface->properties.asKeyValueRange()) {
            const Marshalling::Encoded value = askProperty(message.path(), interfaceName, name, type);
            if (!value.error.isEmpty())
                return message.createErrorReply(QDBusError::Failed, value.error);
            values.insert(name, value.arguments.constFirst());
        }
        return message.createReply(QVariant::fromValue(values));
    }

    DBusConnection *m_owner;
    Interfaces m_interfaces;
    QString m_xml;
};

// A D-Bus error as the callback of call() reports it.
QString errorText(const QDBusError &error)
{
    return error.name() + u": "_s + error.message();
}

// One out argument is the handler's value itself, several are the array it returns.
QVariantList replyValues(const QJSValue &result, const QString &outSignature)
{
    const qsizetype count = Marshalling::completeTypes(outSignature).value_or(QStringList()).size();
    const QVariant value = result.toVariant(QJSValue::ConvertJSObjects);
    if (count == 0)
        return {};
    if (count == 1)
        return {value};
    return value.toList();
}

}

DBusConnection::DBusConnection(QObject *parent)
    : QObject(parent)
    , m_name(u"rekta-shell-dbus-"_s + QUuid::createUuid().toString(QUuid::WithoutBraces))
{
}

DBusConnection::~DBusConnection()
{
    if (!m_connection)
        return;
    // Until this object is unhooked, QtDBus hands it each incoming message with a reference to the connection. One
    // handed over after the last reference is gone revives the connection for a moment, and it is then deleted twice.
    for (const Subscription &subscription : std::as_const(m_subscriptions))
        m_connection->disconnect(subscription.service, subscription.path, subscription.interfaceName, subscription.member,
                                 this, SLOT(deliver(QDBusMessage)));
    for (const QString &path : std::as_const(m_exportedPaths))
        m_connection->unregisterObject(path);
    // The connection closes, and the bus hands its names on, once its last reference is gone.
    m_connection.reset();
    QDBusConnection::disconnectFromBus(m_name);
}

QDBusConnection DBusConnection::connection()
{
    if (!m_connection)
        m_connection = QDBusConnection::connectToBus(m_bus == System ? QDBusConnection::SystemBus : QDBusConnection::SessionBus,
                                                     m_name);
    return *m_connection;
}

bool DBusConnection::listen(const QString &interfaceName, const QString &member, const QString &service, const QString &path)
{
    if (!connection().connect(service, path, interfaceName, member, this, SLOT(deliver(QDBusMessage))))
        return false;
    m_subscriptions.append({service, path, interfaceName, member});
    return true;
}

void DBusConnection::deliver(const QDBusMessage &message)
{
    freeOnBusThread(connection(), message);
    const Marshalling::Decoded decoded = Marshalling::decode(message.arguments());
    if (!decoded.error.isEmpty()) {
        qWarning().noquote() << "DBusConnection: dropped a signal" << message.member() << "from" << message.service() << "-" << decoded.error;
        return;
    }
    Q_EMIT received(message.service(), message.path(), message.interface(), message.member(), decoded.values);
}

void DBusConnection::call(const QString &service,
                          const QString &path,
                          const QString &interfaceName,
                          const QString &method,
                          const QJSValue &args,
                          const QString &signature,
                          const QJSValue &callback,
                          int timeoutMs)
{
    const Marshalling::Encoded encoded = Marshalling::encode(args.toVariant(QJSValue::ConvertJSObjects).toList(), signature);
    if (!encoded.error.isEmpty()) {
        respondLater(callback, encoded.error);
        return;
    }
    const QDBusConnection bus = connection();
    if (!bus.isConnected()) {
        respondLater(callback, errorText(QDBusError(QDBusError::Disconnected, bus.lastError().message())));
        return;
    }
    QDBusMessage message = QDBusMessage::createMethodCall(service, path, interfaceName, method);
    message.setArguments(encoded.arguments);
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(message, timeoutMs), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, callback](QDBusPendingCallWatcher *finished) {
        finished->deleteLater();
        const QDBusMessage reply = finished->reply();
        if (reply.type() == QDBusMessage::ErrorMessage)
            respond(callback, errorText(QDBusError(reply)), {});
        else {
            const Marshalling::Decoded decoded = Marshalling::decode(reply.arguments());
            respond(callback, decoded.error, decoded.values);
        }
    });
}

void DBusConnection::respondLater(const QJSValue &callback, const QString &error)
{
    // Like every answer, this one arrives after call() has returned.
    QTimer::singleShot(0, this, [this, callback, error] {
        respond(callback, error, {});
    });
}

void DBusConnection::respond(const QJSValue &callback, const QString &error, const QVariantList &values)
{
    QJSEngine *engine = qjsEngine(this);
    if (!engine || !callback.isCallable())
        return;
    const QJSValue errorValue = error.isEmpty() ? QJSValue(QJSValue::NullValue) : QJSValue(error);
    const QJSValue result = callback.call({errorValue, engine->toScriptValue(values)});
    if (result.isError())
        qWarning().noquote() << "DBusConnection: the callback threw" << result.toString();
}

bool DBusConnection::own(const QString &name, const QString &path, const QString &introspectionXml)
{
    std::optional<Interfaces> interfaces = readInterfaces(introspectionXml);
    if (!interfaces) {
        qWarning() << "DBusConnection: the introspection XML for" << path << "is not XML or has a type that is not a valid D-Bus signature";
        return false;
    }
    if (!connection().isConnected()) {
        qWarning() << "DBusConnection: no bus to own" << name << "on:" << connection().lastError().message();
        return false;
    }
    auto *object = new ExportedObject(this, *std::move(interfaces), introspectionXml);
    if (!connection().registerVirtualObject(path, object, QDBusConnection::SubPath)) {
        qWarning() << "DBusConnection: cannot export" << path << "for" << name;
        delete object;
        return false;
    }
    m_exportedPaths.append(path);
    // In line behind the current owner and replaceable by the next one, so a reload hands the name on without a gap.
    const QDBusReply<QDBusConnectionInterface::RegisterServiceReply> reply = connection().interface()->registerService(
        name, QDBusConnectionInterface::QueueService, QDBusConnectionInterface::AllowReplacement);
    if (!reply.isValid())
        qWarning() << "DBusConnection: cannot own" << name << reply.error().message();
    return reply.isValid();
}

Marshalling::Encoded DBusConnection::ask(const QString &path,
                                         const QString &interfaceName,
                                         const QString &member,
                                         const QVariantList &args,
                                         const QString &signature,
                                         const Responder::Answer &later,
                                         const QString &sender)
{
    QJSEngine *engine = qjsEngine(this);
    if (!engine || !m_handler.isCallable())
        return {{}, u"no handler answers %1"_s.arg(member)};
    auto *responder = later ? new Responder(later, signature, this) : nullptr;
    QJSValue handle = responder ? engine->newQObject(responder) : QJSValue();
    const QJSValue result = m_handler.call({path, interfaceName, member, engine->toScriptValue(args), handle, sender});
    if (responder && !result.isError() && result.toQObject() == responder)
        return {{}, {}, true};
    delete responder;
    if (result.isError()) {
        // An empty text would read as success to every caller, so an Error thrown without a message still needs one.
        const QString message = result.property(u"message"_s).toString();
        return {{}, message.isEmpty() ? u"the handler of %1 threw"_s.arg(member) : message};
    }
    return Marshalling::encode(replyValues(result, signature), signature);
}

bool DBusConnection::emitSignal(const QString &path,
                                const QString &interfaceName,
                                const QString &member,
                                const QJSValue &args,
                                const QString &signature)
{
    const Marshalling::Encoded encoded = Marshalling::encode(args.toVariant(QJSValue::ConvertJSObjects).toList(), signature);
    if (!encoded.error.isEmpty()) {
        qWarning().noquote() << "DBusConnection: cannot send" << member << encoded.error;
        return false;
    }
    QDBusMessage message = QDBusMessage::createSignal(path, interfaceName, member);
    message.setArguments(encoded.arguments);
    return connection().send(message);
}

Responder::Responder(Answer answer, QString signature, QObject *parent)
    : QObject(parent)
    , m_answer(std::move(answer))
    , m_signature(std::move(signature))
{
}

void Responder::send(const QJSValue &error, const QJSValue &value)
{
    if (!m_answer)
        return;
    const Answer answer = std::exchange(m_answer, nullptr);
    const QString text = error.isNull() || error.isUndefined() ? QString() : error.toString();
    if (!text.isEmpty())
        answer({{}, text});
    else
        answer(Marshalling::encode(replyValues(value, m_signature), m_signature));
    deleteLater();
}
