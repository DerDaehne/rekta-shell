#include "accessiblenodes.h"

#include <QAccessible>
#include <QQuickWindow>

using namespace Qt::StringLiterals;

namespace {
// Only the parent's list of children says what is in the tree: Qt caches the node of an item that is ignored by now.
void collect(QAccessibleInterface *node, const QQuickItem *item, QVariantList &found)
{
    for (int index = 0; index < node->childCount(); ++index) {
        QAccessibleInterface *child = node->child(index);
        const auto *childItem = qobject_cast<const QQuickItem *>(child->object());
        if (child->state().invisible)
            continue;
        if (childItem == item || item->isAncestorOf(childItem)) {
            found.append(QVariantMap{{u"role"_s, int(child->role())},
                                     {u"name"_s, child->text(QAccessible::Name)},
                                     {u"checked"_s, bool(child->state().checked)}});
        }
        collect(child, item, found);
    }
}
}

bool AccessibleNodes::act(QQuickItem *item, const QString &action) const
{
    auto *node = QAccessible::queryAccessibleInterface(item);
    auto *actions = node ? node->actionInterface() : nullptr;
    if (!actions || !actions->actionNames().contains(action))
        return false;
    actions->doAction(action);
    return true;
}

QVariantList AccessibleNodes::under(QQuickItem *item) const
{
    QVariantList found;
    if (item && item->window())
        collect(QAccessible::queryAccessibleInterface(item->window()), item, found);
    return found;
}
