// SPDX-License-Identifier: MIT
#include "glide.h"

#include <QObject>

#include <algorithm>
#include <cmath>
#include <utility>

namespace KWin
{

qreal distance(const RectF &a, const RectF &b)
{
    return std::max({std::abs(a.left() - b.left()), std::abs(a.top() - b.top()), std::abs(a.right() - b.right()),
                     std::abs(a.bottom() - b.bottom())});
}

qreal distance(const QSizeF &a, const QSizeF &b)
{
    return std::max(std::abs(a.width() - b.width()), std::abs(a.height() - b.height()));
}

bool same(const RectF &a, const RectF &b)
{
    return distance(a, b) < 1;
}

bool same(const QSizeF &a, const QSizeF &b)
{
    return distance(a, b) < 1;
}

static RectF between(const RectF &a, const RectF &b, qreal share)
{
    const auto mix = [share](qreal x, qreal y) {
        return x + (y - x) * share;
    };
    return RectF(QPointF(mix(a.left(), b.left()), mix(a.top(), b.top())),
                 QPointF(mix(a.right(), b.right()), mix(a.bottom(), b.bottom())));
}

Glide::Glide(QObject *rules, const RectF &frame)
    : from(frame)
    , to(frame)
    , m_rules(rules)
    , m_origin(frame)
    , m_box(frame)
    , m_duration(rules->property("duration").toReal())
{
}

void Glide::aim(const RectF &target, const RectF &frame)
{
    if (!m_answered && !same(to.size(), target.size())) {
        m_superseded.push_back(to.size());
    }
    to = target;
    m_answered = same(frame.size(), target.size());
    m_drawnAt.reset();
    gaveUp = false;
    wakes = false;
    settle();
}

void Glide::turn(const RectF &target, const RectF &frame)
{
    const RectF shown = box();
    m_duration = m_rules->property("duration").toReal();
    if (same(target, m_origin)) {
        m_duration = rule("timeBack", distance(shown, target), distance(m_origin, to));
        m_origin = to;
    }
    from = shown;
    m_setOffAt.reset();
    aim(target, frame);
}

// A program answers what it was asked in order, late if it is slow: a size nearer to an earlier ask than to the latest
// is not the new one yet.
void Glide::answer(const RectF &frame)
{
    const qreal off = distance(frame.size(), to.size());
    m_answered = std::ranges::none_of(m_superseded, [&frame, off](const QSizeF &earlier) {
        return distance(frame.size(), earlier) < off;
    });
    if (!m_answered) {
        m_drawnAt.reset();
        settle();
        return;
    }
    m_superseded.clear();
    to = frame;
    settle();
}

void Glide::giveUp(const RectF &frame)
{
    turn(frame, frame);
    gaveUp = true;
}

void Glide::advance(std::chrono::nanoseconds at, bool drawn)
{
    if (!m_setOffAt) {
        m_setOffAt = at;
    }
    m_now = at;
    if (!m_drawnAt && m_answered && drawn) {
        m_drawnAt = elapsed();
        m_looked = false;
    }
    settle();
}

bool Glide::seen() const
{
    return m_setOffAt.has_value();
}

// Another screen may have presented the frame it set off in a little later than this one its own.
qreal Glide::elapsed() const
{
    return m_setOffAt ? std::max(0.0, std::chrono::duration<double, std::milli>(m_now - *m_setOffAt).count()) : 0;
}

RectF Glide::box() const
{
    return m_box;
}

qreal Glide::pictureShown() const
{
    return resizes ? m_pictureShown : 1;
}

bool Glide::takesFirstLook()
{
    return m_drawnAt && !std::exchange(m_looked, true);
}

void Glide::settle()
{
    m_box = between(from, to, rule("progress", elapsed(), m_duration));
    m_pictureShown = m_drawnAt ? rule("pictureShown", elapsed(), m_duration, *m_drawnAt) : 0;
}

bool Glide::waits() const
{
    return resizes && !m_drawnAt && elapsed() >= m_duration;
}

qreal Glide::patience() const
{
    return m_rules->property("programWait").toReal() - elapsed();
}

bool Glide::over() const
{
    return seen() && elapsed() >= m_duration && pictureShown() >= 1;
}

qreal Glide::rule(const char *name, qreal a, qreal b, qreal c) const
{
    double result = 0;
    QMetaObject::invokeMethod(m_rules, name, qReturnArg(result), double(a), double(b), double(c));
    return result;
}

qreal Glide::rule(const char *name, qreal a, qreal b) const
{
    double result = 0;
    QMetaObject::invokeMethod(m_rules, name, qReturnArg(result), double(a), double(b));
    return result;
}

} // namespace KWin
