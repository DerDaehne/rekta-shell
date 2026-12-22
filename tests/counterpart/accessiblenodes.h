#pragma once

#include <QObject>
#include <QQuickItem>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

// The accessibility tree as the bridge to a screen reader walks it, from the window down. Asking attaches nothing to an
// item, unlike reading its Accessible properties in QML.
class AccessibleNodes : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    // The role, name and checked state of each shown node at and under the item, in the tree's order.
    Q_INVOKABLE QVariantList under(QQuickItem *item) const;
    // Does the action on the item's node as the bridge does for a screen reader; false when the node does not offer it.
    Q_INVOKABLE bool act(QQuickItem *item, const QString &action) const;
};
