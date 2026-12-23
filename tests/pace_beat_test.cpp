#include "beat.h"

#include <algorithm>
#include <cmath>
#include <cstdio>

namespace
{

constexpr double ms = 1e6;
constexpr double rate = 165;
constexpr double interval = 1e9 / rate;
constexpr int first = 1;
constexpr int second = 2;

int failures = 0;

void atMost(double value, double limit, const char *behaviour)
{
    const bool holds = value <= limit;
    std::printf("%s: %s (%.2f ms, at most %.2f)\n", holds ? "PASS" : "FAIL", behaviour, value / ms, limit / ms);
    failures += !holds;
}

void framesFollowTheScreenFromTheSecondOneOn()
{
    Beat beat;
    beat.frame(&first, 0, rate);
    double off = 0;
    for (int i = 0; i < 30; ++i) {
        const double shown = 1 * ms + i * interval;
        off = std::max(off, std::abs(beat.frame(&first, shown, rate) - shown));
    }
    atMost(off, 0.1 * ms, "a first frame that began at once leaves the beat on the screen's");
}

void windowsOfOneScreenShowTheSameTime()
{
    Beat beat;
    double apart = 0;
    for (int i = 0; i < 60; ++i) {
        const bool swapped = i % 2;
        const double now = i * interval;
        const double one = beat.frame(swapped ? &second : &first, now, rate);
        const double other = beat.frame(swapped ? &first : &second, now + 0.5 * ms, rate);
        apart = std::max(apart, std::abs(one - other));
    }
    atMost(apart, 0.1 * ms, "two windows of one screen show the same time, whichever draws first");
}

void aWindowThatJoinsLaterAndDrawsFirstKeepsUp()
{
    Beat beat;
    double apart = 0;
    for (int i = 0; i < 60; ++i) {
        const double now = i * interval;
        const double joined = i < 5 ? 0 : beat.frame(&second, now, rate);
        const double other = beat.frame(&first, now + 0.5 * ms, rate);
        apart = i < 5 ? 0 : std::max(apart, std::abs(joined - other));
    }
    atMost(apart, 0.1 * ms, "a window that joins later and draws first shows no older time");
}

void aPauseStartsTheBeatAnew()
{
    Beat beat;
    for (int i = 0; i < 10; ++i) {
        beat.frame(&first, i * interval, rate);
    }
    const double afterPause = 20 * interval;
    atMost(std::abs(beat.frame(&first, afterPause, rate) - afterPause), 0.1 * ms, "after a pause the next frame shows the clock's time");
}

}

int main()
{
    framesFollowTheScreenFromTheSecondOneOn();
    windowsOfOneScreenShowTheSameTime();
    aWindowThatJoinsLaterAndDrawsFirstKeepsUp();
    aPauseStartsTheBeatAnew();
    return failures;
}
