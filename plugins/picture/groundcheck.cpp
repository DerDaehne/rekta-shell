#include "groundcheck.h"

#include "ground.h"

#include <QFuture>
#include <QImageReader>
#include <QPromise>
#include <QThreadPool>

#include <cmath>
#include <memory>

using namespace Qt::StringLiterals;

namespace
{

QVariantMap answerOf(const Ground::Samples &samples, const Ground::Advice &advice)
{
    QStringList bands;
    QVariantList cells;
    for (const QRgb band : samples.bands)
        bands.append(Ground::hex(band));
    for (const auto &[dark, light] : samples.cells)
        cells.append(QVariant(QStringList{Ground::hex(dark), Ground::hex(light)}));
    return {
        {u"picture"_s, true},
        {u"calm"_s, advice.calm},
        {u"grey"_s, advice.grey},
        {u"busy"_s, advice.busy},
        {u"chroma"_s, advice.chroma},
        {u"bands"_s, bands},
        {u"cells"_s, cells},
    };
}

// The size to read a picture in: at most what Qt's allocation limit lets one image take, so a picture the shell shows
// (it reads at screen size) is never "no picture" here. Only above about 64 MP is it read smaller than whole.
QSize readableSize(const QSize &stored)
{
    const qint64 limit = qint64(QImageReader::allocationLimit()) << 20;
    const qint64 bytes = qint64(stored.width()) * stored.height() * 4;
    if (limit == 0 || bytes <= limit)
        return stored;
    // JPEG decodes in whole eighths of its size, rounded up to the next one, before it scales: so whole eighths that fit.
    int eighths = int(std::sqrt(double(limit) / double(bytes)) * 8);
    while (eighths > 1 && qint64((stored.width() * eighths + 7) / 8) * ((stored.height() * eighths + 7) / 8) * 4 > limit)
        --eighths;
    return {qMax(1, stored.width() * eighths / 8), qMax(1, stored.height() * eighths / 8)};
}

// The picture as its orientation shows it, as a browser decodes it: Rekta reads every pixel, since samples miss fine
// stripes. Its memory goes with the image as the measuring ends.
QVariantMap measureFile(const QString &path, QRgb bg, QRgb glass)
{
    QImageReader reader(path);
    reader.setAutoTransform(true);
    const QSize stored = reader.size();
    if (stored.isValid() && readableSize(stored) != stored)
        reader.setScaledSize(readableSize(stored));
    QImage picture;
    if (!reader.read(&picture))
        return {{u"picture"_s, false}};
    const Ground::Samples samples = Ground::samples(picture, bg);
    return answerOf(samples, Ground::advice(samples, glass));
}

}

GroundCheck::GroundCheck(QObject *parent)
    : QObject(parent)
{
}

QStringList GroundCheck::patterns() const
{
    QStringList patterns;
    for (const QByteArray &format : QImageReader::supportedImageFormats())
        patterns.append(u"*."_s + QString::fromLatin1(format));
    return patterns;
}

int GroundCheck::measure(const QString &path, const QColor &bg, const QColor &glass)
{
    const int number = ++m_measures;
    auto promise = std::make_shared<QPromise<QVariantMap>>();
    // Attached before the measuring starts: on a future already finished Qt calls the continuation at once.
    promise->future().then(this, [this, number](const QVariantMap &answer) {
        emit measured(number, answer);
    });
    QThreadPool::globalInstance()->start([promise, path, bg = bg.rgb(), glass = glass.rgba()] {
        promise->start();
        promise->addResult(measureFile(path, bg, glass));
        promise->finish();
    });
    return number;
}

QString GroundCheck::pathOf(const QUrl &file) const
{
    return file.isLocalFile() ? file.toLocalFile() : QString();
}
