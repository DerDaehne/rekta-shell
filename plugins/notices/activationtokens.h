#pragma once

#include <QJSValue>
#include <QObject>
#include <QtQml/qqmlregistration.h>

// Tokens of xdg_activation_v1: a program that is handed one may bring its window to the front. The compositor grants one
// for the person's last press or key.
class ActivationTokens : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    // Calls back done(token) after it has returned; the token is empty where the platform has none.
    Q_INVOKABLE void ask(const QJSValue &done);
};
