#pragma once

#include <QImage>
#include <QList>
#include <QRgb>
#include <QString>

#include <utility>

// Rekta's advice on a ground (shell.md:167–193), ported line for line from rekta.color.js
// (scripts/lib/color.mjs:175–221) so the shell measures as Rekta does: a grid of 16 × 9 cells over the whole picture as
// seen, each cell's band and its darkest and lightest colour, then whether the ground is calm and grey under glass.
namespace Ground
{

struct Samples {
    // Per cell, row by row: the average of its stored sRGB values, what a blur leaves of it.
    QList<QRgb> bands;
    // Per cell: its darkest and its lightest colour.
    QList<std::pair<QRgb, QRgb>> cells;
};

struct Advice {
    // No more than a quarter of the cells is busy.
    bool calm;
    // The glass over every band stays a grey.
    bool grey;
    // The share of cells that hold more than 3:1 inside.
    double busy;
    // The highest OKLCH chroma of the glass over a band.
    double chroma;
};

// groundSamples() of the picture laid over the opaque `bg`, so its alpha is never read.
Samples samples(const QImage &picture, QRgb bg);
// groundCheck() with the theme's glass, which may be translucent.
Advice advice(const Samples &samples, QRgb glass);
// A colour as #rrggbb, as Rekta writes one.
QString hex(QRgb colour);

}
