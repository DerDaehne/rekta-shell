#include "ground.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <vector>

namespace
{

// GROUND (color.mjs:180) and the chroma under which Rekta counts a colour as grey, APART.grey (color.mjs:88).
constexpr int columns = 16;
constexpr int rows = 9;
constexpr int cellCount = columns * rows;
constexpr double inside = 3;
constexpr double busyAtMost = 0.25;
constexpr double greyBelow = 0.05;

double lin(double v)
{
    return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
}

// LIN (color.mjs:181): each stored byte in linear light.
const std::array<double, 256> &linear()
{
    static const std::array<double, 256> table = [] {
        std::array<double, 256> values{};
        for (int v = 0; v < 256; ++v)
            values[v] = lin(v / 255.0);
        return values;
    }();
    return table;
}

double luminance(QRgb colour)
{
    const auto &l = linear();
    return 0.2126 * l[qRed(colour)] + 0.7152 * l[qGreen(colour)] + 0.0722 * l[qBlue(colour)];
}

// toHex8() of one channel (color.mjs:19–22).
int toByte(double v)
{
    return int(std::round(std::min(1.0, std::max(0.0, v)) * 255));
}

// over() (color.mjs:25–28): a colour laid over an opaque one, alpha compositing in sRGB.
QRgb over(QRgb top, QRgb under)
{
    const double a = qAlpha(top) / 255.0;
    const auto mix = [a](int t, int u) {
        return toByte(t / 255.0 * a + u / 255.0 * (1 - a));
    };
    return qRgb(mix(qRed(top), qRed(under)), mix(qGreen(top), qGreen(under)), mix(qBlue(top), qBlue(under)));
}

// A pixel as seen: an opaque one as it is, which over() would give back unchanged.
QRgb seen(QRgb pixel, QRgb bg)
{
    return qAlpha(pixel) == 255 ? pixel : over(pixel, bg);
}

// The chroma of oklch() (color.mjs:43–49, :69–72).
double chroma(QRgb colour)
{
    const auto &l = linear();
    const double r = l[qRed(colour)], g = l[qGreen(colour)], b = l[qBlue(colour)];
    const double cl = std::cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const double cm = std::cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const double cs = std::cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    const double labA = 1.9779984951 * cl - 2.428592205 * cm + 0.4505937099 * cs;
    const double labB = 0.0259040371 * cl + 0.7827717662 * cm - 0.808675766 * cs;
    return std::hypot(labA, labB);
}

// One cell of the grid as groundSamples() fills it (color.mjs:186–198).
struct Cell {
    quint64 red = 0, green = 0, blue = 0, count = 0;
    double low = 2, high = -1;
    QRgb dark = 0, light = 0;

    void take(QRgb colour)
    {
        const double y = luminance(colour);
        red += qRed(colour);
        green += qGreen(colour);
        blue += qBlue(colour);
        count += 1;
        if (y < low) {
            low = y;
            dark = colour;
        }
        if (y > high) {
            high = y;
            light = colour;
        }
    }

    QRgb band() const
    {
        const auto mean = [this](quint64 sum) {
            return toByte(double(sum) / double(count) / 255);
        };
        return qRgb(mean(red), mean(green), mean(blue));
    }
};

// A picture smaller than the grid leaves cells without a pixel: each takes the pixel under its centre
// (color.mjs:199–204).
void fillEmpty(std::vector<Cell> &cells, const QImage &picture, QRgb bg)
{
    const int width = picture.width(), height = picture.height();
    for (int c = 0; c < cellCount; ++c) {
        if (cells[c].count > 0)
            continue;
        const int x = int(std::floor(((c % columns) + 0.5) * width / columns));
        const int y = int(std::floor(((c / columns) + 0.5) * height / rows));
        cells[c].take(seen(picture.pixel(x, y), bg));
    }
}

bool busy(const std::pair<QRgb, QRgb> &cell)
{
    const double dark = luminance(cell.first), light = luminance(cell.second);
    return (std::max(dark, light) + 0.05) / (std::min(dark, light) + 0.05) > inside;
}

}

namespace Ground
{

Samples samples(const QImage &picture, QRgb bg)
{
    // Opaque RGB32 has the layout of ARGB32 already; other formats are converted once.
    const bool asIs = picture.format() == QImage::Format_ARGB32 || picture.format() == QImage::Format_RGB32;
    const QImage straight = asIs ? picture : picture.convertedTo(QImage::Format_ARGB32);
    const int width = straight.width(), height = straight.height();
    std::vector<Cell> cells(cellCount);
    for (int y = 0; y < height; ++y) {
        const auto *line = reinterpret_cast<const QRgb *>(straight.constScanLine(y));
        Cell *row = cells.data() + qint64(y) * rows / height * columns;
        for (int x = 0; x < width; ++x)
            row[qint64(x) * columns / width].take(seen(line[x], bg));
    }
    fillEmpty(cells, straight, bg);
    Samples result;
    for (const Cell &cell : cells) {
        result.bands.append(cell.band());
        result.cells.append({cell.dark, cell.light});
    }
    return result;
}

Advice advice(const Samples &samples, QRgb glass)
{
    double most = -std::numeric_limits<double>::infinity();
    for (const QRgb band : samples.bands)
        most = std::max(most, chroma(over(glass, band)));
    const auto busyCells = std::count_if(samples.cells.cbegin(), samples.cells.cend(), busy);
    const double share = double(busyCells) / double(samples.cells.size());
    return {share <= busyAtMost, most < greyBelow, share, most};
}

QString hex(QRgb colour)
{
    return QString::asprintf("#%02x%02x%02x", qRed(colour), qGreen(colour), qBlue(colour));
}

}
