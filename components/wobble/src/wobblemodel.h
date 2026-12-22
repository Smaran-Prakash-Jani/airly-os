/*
    The wobble's springs: a 4 x 4 net of points that follows a window.
    Based on KWin's Wobbly Windows effect.

    SPDX-FileCopyrightText: 2008 Cédric Borgese <cedric.borgese@gmail.com>
    SPDX-FileCopyrightText: 2026 Airly OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#pragma once

#include <algorithm>
#include <array>
#include <cmath>

namespace Airly
{

struct WobblePoint {
    double x = 0;
    double y = 0;
};

struct WobbleFrame {
    double x = 0;
    double y = 0;
    double width = 0;
    double height = 0;
};

struct WobbleSprings {
    double stiffness = 0.15;
    double drag = 0.80;
    double moveFactor = 0.10;
};

class WobbleModel
{
public:
    static constexpr int Side = 4;
    static constexpr int Count = Side * Side;
    /// The springs are tuned for steps of this length; other lengths would feel different.
    static constexpr double StepMs = 10.0;

    using Points = std::array<WobblePoint, Count>;

    /// Which edges may bend. Resizing lets go of an edge only once it has moved.
    bool left = true;
    bool top = true;
    bool right = true;
    bool bottom = true;

    void reset(const WobbleFrame &frame)
    {
        m_position = m_previous = rest(frame);
        m_velocity = {};
        m_pinned = -1;
        m_ahead = 0;
        m_wobbling = false;
    }

    /// Holds the net at the point nearest to the pointer, and only there. KWin keeps the points of
    /// earlier grabs held as well, so a window grabbed a few times in a row bent out of shape.
    void grab(const WobbleFrame &frame, double x, double y)
    {
        const auto nearest = [](double offset, double length) {
            return length > 0 ? std::clamp(int(offset / (length / (Side - 1)) + 0.5), 0, Side - 1) : 0;
        };
        m_pinned = nearest(y - frame.y, frame.height) * Side + nearest(x - frame.x, frame.width);
    }

    /// Moves on by `ms`. The springs are always worked out up to one step ahead, and point() gives
    /// the place in between for this very moment: smooth at any refresh rate, and never late.
    void advance(const WobbleFrame &frame, const WobbleSprings &springs, double ms)
    {
        m_ahead -= ms;
        while (m_ahead < 0) {
            step(frame, springs);
            m_ahead += StepMs;
        }
    }

    bool wobbling() const
    {
        return m_wobbling;
    }

    /// The net's point `index` at this moment.
    WobblePoint point(int index) const
    {
        const double t = 1.0 - m_ahead / StepMs;
        const WobblePoint &a = m_previous[index];
        const WobblePoint &b = m_position[index];
        return {a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t};
    }

private:
    static Points rest(const WobbleFrame &frame)
    {
        Points points;
        for (int j = 0; j < Side; ++j) {
            for (int i = 0; i < Side; ++i) {
                points[j * Side + i] = {frame.x + frame.width * i / (Side - 1), frame.y + frame.height * j / (Side - 1)};
            }
        }
        return points;
    }

    /// Evens each point out with those around it (itself counting for half).
    static void smooth(Points &points)
    {
        const Points before = points;
        for (int j = 0; j < Side; ++j) {
            for (int i = 0; i < Side; ++i) {
                WobblePoint sum;
                int around = 0;
                for (int v = std::max(j - 1, 0); v <= std::min(j + 1, Side - 1); ++v) {
                    for (int u = std::max(i - 1, 0); u <= std::min(i + 1, Side - 1); ++u) {
                        if (u != i || v != j) {
                            sum.x += before[v * Side + u].x;
                            sum.y += before[v * Side + u].y;
                            ++around;
                        }
                    }
                }
                WobblePoint &point = points[j * Side + i];
                point.x = (sum.x + around * point.x) / (2 * around);
                point.y = (sum.y + around * point.y) / (2 * around);
            }
        }
    }

    void step(const WobbleFrame &frame, const WobbleSprings &springs)
    {
        const Points origin = rest(frame);
        const double dx = frame.width / (Side - 1);
        const double dy = frame.height / (Side - 1);

        Points acceleration;
        for (int j = 0; j < Side; ++j) {
            for (int i = 0; i < Side; ++i) {
                const int index = j * Side + i;
                const WobblePoint &at = m_position[index];
                WobblePoint pull;
                if (index == m_pinned) {
                    pull = {origin[index].x - at.x, origin[index].y - at.y};
                } else {
                    // A spring to each direct neighbour, at rest when it is its usual distance away.
                    int neighbours = 0;
                    const auto spring = [&](int u, int v) {
                        if (u < 0 || v < 0 || u >= Side || v >= Side) {
                            return;
                        }
                        const WobblePoint &other = m_position[v * Side + u];
                        pull.x += other.x - at.x - (u - i) * dx;
                        pull.y += other.y - at.y - (v - j) * dy;
                        ++neighbours;
                    };
                    spring(i - 1, j);
                    spring(i + 1, j);
                    spring(i, j - 1);
                    spring(i, j + 1);
                    pull.x /= neighbours;
                    pull.y /= neighbours;
                }
                acceleration[index] = {pull.x * springs.stiffness, pull.y * springs.stiffness};
            }
        }
        smooth(acceleration);

        double moving = 0;
        double pulling = 0;
        for (int i = 0; i < Count; ++i) {
            const double ax = std::clamp(acceleration[i].x, -Fastest, Fastest);
            const double ay = std::clamp(acceleration[i].y, -Fastest, Fastest);
            m_velocity[i] = {ax * StepMs + m_velocity[i].x * springs.drag, ay * StepMs + m_velocity[i].y * springs.drag};
            pulling += std::abs(ax) + std::abs(ay);
        }
        smooth(m_velocity);

        m_previous = m_position;
        for (int i = 0; i < Count; ++i) {
            WobblePoint &velocity = m_velocity[i];
            velocity.x = std::clamp(velocity.x, -Fastest, Fastest);
            velocity.y = std::clamp(velocity.y, -Fastest, Fastest);
            m_position[i].x += velocity.x * StepMs * springs.moveFactor;
            m_position[i].y += velocity.y * StepMs * springs.moveFactor;
            moving += std::abs(velocity.x) + std::abs(velocity.y);
        }

        // An edge that may not bend keeps all but the opposite side in place.
        for (int j = 0; j < Side; ++j) {
            for (int i = 0; i < Side; ++i) {
                const int index = j * Side + i;
                if ((!top && j < Side - 1) || (!bottom && j > 0)) {
                    m_position[index].y = origin[index].y;
                }
                if ((!left && i < Side - 1) || (!right && i > 0)) {
                    m_position[index].x = origin[index].x;
                }
            }
        }

        m_wobbling = pulling >= Still || moving >= Still;
    }

    static constexpr double Fastest = 1000.0;
    static constexpr double Still = 0.5; ///< all points together: nothing left to see

    Points m_position;
    Points m_previous;
    Points m_velocity;
    int m_pinned = -1;
    double m_ahead = 0; ///< how far m_position is ahead of this moment, ms
    bool m_wobbling = false;
};

} // namespace Airly
