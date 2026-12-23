#pragma once

#include <set>

// The frames of one screen as an even beat. All times are in nanoseconds since the animations started.
//
// A frame begins a little early or late, as busy as the machine is, but shows at an even pace. So each one counts as one
// interval of its screen, and an eighth of what the clock says otherwise is made up for. The interval itself follows
// more slowly, for a screen whose rate varies. Only after a real pause, or once the screen has another rate, does the
// beat start anew: from the second frame on, as the first one begins at once and only the next waits for the screen.
class Beat
{
public:
    // The time to show in the frame that this window begins now, on a screen of this many frames a second.
    double frame(const void *window, double now, double rate)
    {
        const double late = now - m_time - m_interval;
        if (m_rate != rate || late > 1.5 * m_interval) {
            *this = Beat(now, 1e9 / rate, rate, window, false);
        } else if (!m_drawn.contains(window) && late < -m_interval / 2) {
            // Another window of the same frame.
            m_drawn.insert(window);
        } else if (!m_onScreen) {
            *this = Beat(now, m_interval, rate, window, true);
        } else {
            *this = Beat(m_time + m_interval + late / 8, m_interval + late / 256, rate, window, true);
        }
        return m_time;
    }

    Beat() = default;

private:
    Beat(double time, double interval, double rate, const void *window, bool onScreen)
        : m_time(time)
        , m_interval(interval)
        , m_rate(rate)
        , m_drawn{window}
        , m_onScreen(onScreen)
    {
    }

    double m_time = 0;
    double m_interval = 0;
    double m_rate = 0;
    std::set<const void *> m_drawn;
    bool m_onScreen = false;
};
