// SPDX-License-Identifier: MIT
#pragma once

#include "boxpainter.h"
#include "core/rect.h"
#include "scene/item.h"

#include <QSizeF>

#include <chrono>
#include <optional>
#include <vector>

class QObject;

namespace KWin
{

qreal distance(const RectF &a, const RectF &b);
qreal distance(const QSizeF &a, const QSizeF &b);
// Within less than a logical pixel.
bool same(const RectF &a, const RectF &b);
bool same(const QSizeF &a, const QSizeF &b);

// One window on its way from `from` to `to`, by the rules of WindowGlide in the Rekta module. All times are those at
// which a screen presents a frame.
class Glide
{
public:
    Glide(QObject *rules, const RectF &frame);

    // Towards `target`, the window's frame being `frame`.
    void aim(const RectF &target, const RectF &frame);
    // From where it shows, once it has been seen on its way, towards another target or back.
    void turn(const RectF &target, const RectF &frame);
    // The window's frame changed to a size asked for, or to the one its program took instead.
    void answer(const RectF &frame);
    void giveUp(const RectF &frame);
    // To the frame presented at `at`; `drawn` as the program's picture has the size of the window's frame.
    void advance(std::chrono::nanoseconds at, bool drawn);

    bool seen() const;
    RectF box() const;
    // How much of the window's own picture shows.
    qreal pictureShown() const;
    // True once, in the first frame that has the new picture: drawing it then, still unseen, uploads it and its title bar,
    // which else came for all windows in one frame, late, as they begin to show.
    bool takesFirstLook();
    // The box stands at its end and its program has not drawn the new size yet.
    bool waits() const;
    // How long it still waits, in ms.
    qreal patience() const;
    bool over() const;

    RectF from;
    RectF to;
    // Its size changes, so its own picture is hidden until the end of the way.
    bool resizes = false;
    // The last picture stays in sight until the new one is there.
    bool keepsPicture = false;
    bool gaveUp = false;
    // A timer will end the waiting.
    bool wakes = false;
    BoxPicture picture;
    // Keeps the window off planes of its own, where it would show unmoved.
    ItemEffect held;

private:
    // Asks the rules once for all that draw this frame.
    void settle();
    qreal elapsed() const;
    qreal rule(const char *name, qreal a, qreal b, qreal c) const;
    qreal rule(const char *name, qreal a, qreal b) const;

    QObject *m_rules;
    // Where the whole way began, for the share of it that is left when it turns back.
    RectF m_origin;
    RectF m_box;
    qreal m_duration;
    std::optional<std::chrono::nanoseconds> m_setOffAt;
    std::chrono::nanoseconds m_now{0};
    // Sizes asked for before the one it heads for and not answered, which the program may still draw.
    std::vector<QSizeF> m_superseded;
    bool m_answered = true;
    std::optional<qreal> m_drawnAt;
    bool m_looked = false;
    qreal m_pictureShown = 0;
};

} // namespace KWin
