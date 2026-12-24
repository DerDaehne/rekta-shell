#include "activationtokens.h"

#include <KWaylandExtras>

#include <QDebug>
#include <QGuiApplication>

void ActivationTokens::ask(const QJSValue &done)
{
    // Without an app id: named, KWin would show the app as starting until it opens a window, which many an action never does.
    KWaylandExtras::xdgActivationToken(QGuiApplication::focusWindow(), QString()).then(this, [done](const QString &token) {
        const QJSValue result = done.call({token});
        if (result.isError())
            qWarning().noquote() << "ActivationTokens: the callback threw" << result.toString();
    });
}
