#pragma once

#include <QColor>
#include <QObject>
#include <QStringList>
#include <QUrl>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// Rekta's advice on a picture a person chooses as the ground (shell.md:162–195): every pixel of it read and measured as
// seen over the theme's bg, on the thread pool, so the GUI thread only starts it and takes the answer. The settings app
// measures, once, when a picture is chosen; the shell never does.
class GroundCheck : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    // The file name patterns of the pictures Qt can read, for a file dialog's filter.
    Q_PROPERTY(QStringList patterns READ patterns CONSTANT FINAL)

public:
    explicit GroundCheck(QObject *parent = nullptr);

    QStringList patterns() const;

    // Starts measuring the picture at `path` laid over `bg` with the theme's `glass`, and returns the number `measured`
    // answers with. A later measuring does not stop an earlier one; whoever asked drops the answers it no longer wants.
    Q_INVOKABLE int measure(const QString &path, const QColor &bg, const QColor &glass);
    // The local path of a file a dialog names by URL; "" for one that is not local.
    Q_INVOKABLE QString pathOf(const QUrl &file) const;

signals:
    // {picture: false} for a file Qt cannot read as a picture; else {picture: true, calm, grey, busy, chroma, bands,
    // cells}, the bands as #rrggbb and each cell as [darkest, lightest].
    void measured(int number, const QVariantMap &result);

private:
    int m_measures = 0;
};
