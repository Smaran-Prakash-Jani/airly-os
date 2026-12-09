// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "pixelsnow.h"

#include <QQuickWindow>
#include <QSGSimpleTextureNode>

#include <algorithm>
#include <array>
#include <cmath>

namespace
{
constexpr int Layers = 5;
// Far to near: share of the flakes, falling speed (logical pixels a second) and brightness.
constexpr std::array<float, Layers> Share = {0.42f, 0.28f, 0.17f, 0.09f, 0.04f};
constexpr std::array<float, Layers> Fall = {13.0f, 20.0f, 30.0f, 43.0f, 60.0f};
constexpr std::array<float, Layers> Light = {0.38f, 0.55f, 0.72f, 0.88f, 1.0f};
// Flakes of the near layers (from this one on) land on the drift; farther ones fall behind it.
constexpr int LandingLayer = 2;
constexpr float IntroSeconds = 1.6f;
constexpr int MaxFlakes = 3600;

// The crystals, two shapes per layer: '#' the bright core, '+' the arms, '-' the faint tips.
struct Sprite {
    int size = 1;
    std::vector<float> cells;
};

Sprite sprite(std::initializer_list<const char *> rows)
{
    Sprite s;
    s.size = int(rows.size());
    s.cells.assign(size_t(s.size * s.size), 0.0f);
    int y = 0;
    for (const char *row : rows) {
        for (int x = 0; x < s.size && row[x] != '\0'; ++x) {
            const char c = row[x];
            s.cells[size_t(y * s.size + x)] = c == '#' ? 1.0f : c == '+' ? 0.62f : c == '-' ? 0.32f : 0.0f;
        }
        ++y;
    }
    return s;
}

const std::array<std::array<Sprite, 2>, Layers> &sprites()
{
    static const std::array<std::array<Sprite, 2>, Layers> table = {{
        {sprite({"#"}), sprite({"#"})},
        {sprite({" + ", "+#+", " + "}), sprite({"+ +", " # ", "+ +"})},
        {sprite({"  -  ", "  +  ", "-+#+-", "  +  ", "  -  "}), sprite({"-   -", " + + ", "  #  ", " + + ", "-   -"})},
        {sprite({"   -   ", " - + - ", "  +#+  ", "-+###+-", "  +#+  ", " - + - ", "   -   "}),
         sprite({"-  +  -", " + + + ", "  +#+  ", "+++#+++", "  +#+  ", " + + + ", "-  +  -"})},
        {sprite({"    -    ", " -  +  - ", "  + + +  ", "   +#+   ", "-++###++-", "   +#+   ", "  + + +  ", " -  +  - ", "    -    "}),
         sprite({"   -+-   ", "  - + -  ", " - +#+ - ", "-  +#+  -", "++##+##++", "-  +#+  -", " - +#+ - ", "  - + -  ", "   -+-   "})},
    }};
    return table;
}

// Ordered dither, for the shading of the drift.
constexpr std::array<int, 16> Bayer = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};

quint32 mix(quint32 a, quint32 b, quint32 c)
{
    quint32 h = a * 0x9E3779B1u ^ (b + 0x7F4A7C15u) * 0x85EBCA77u ^ (c + 0x165667B1u) * 0xC2B2AE3Du;
    h ^= h >> 15;
    h *= 0x2C1B3C6Du;
    h ^= h >> 12;
    return h;
}
}

PixelSnow::PixelSnow(QQuickItem *parent)
    : QQuickItem(parent)
    , m_random(std::random_device{}())
{
    setFlag(ItemHasContents);
    m_timer.setTimerType(Qt::PreciseTimer);
    // About 60 steps a second whatever the display's rate: the snow moves a whole snow pixel at a
    // time, so more would not look smoother, and the computer stays cool while it is left alone.
    m_timer.setInterval(16);
    connect(&m_timer, &QTimer::timeout, this, &PixelSnow::tick);
    buildPalette();
}

void PixelSnow::setRunning(bool running)
{
    if (m_running == running) {
        return;
    }
    m_running = running;
    if (running) {
        m_clock.start();
        m_timer.start();
    } else {
        m_timer.stop();
    }
    Q_EMIT runningChanged();
}

void PixelSnow::setColor(const QColor &color)
{
    if (m_color == color) {
        return;
    }
    m_color = color;
    buildPalette();
    Q_EMIT colorChanged();
}

void PixelSnow::setCellSize(qreal size)
{
    size = std::clamp(size, 1.0, 12.0);
    if (qFuzzyCompare(m_cellSize, size)) {
        return;
    }
    m_cellSize = size;
    layout();
    Q_EMIT cellSizeChanged();
}

void PixelSnow::setDensity(qreal density)
{
    density = std::clamp(density, 0.0, 1.0);
    if (qFuzzyCompare(m_density, density)) {
        return;
    }
    m_density = density;
    populate();
    Q_EMIT densityChanged();
}

void PixelSnow::setWind(qreal wind)
{
    wind = std::clamp(wind, -1.0, 1.0);
    if (qFuzzyCompare(m_wind, wind)) {
        return;
    }
    m_wind = wind;
    Q_EMIT windChanged();
}

void PixelSnow::setSeed(int seed)
{
    if (m_seed == seed) {
        return;
    }
    m_seed = seed;
    m_random.seed(quint32(seed) * 2654435761u ^ std::random_device{}());
    Q_EMIT seedChanged();
}

float PixelSnow::uniform(float from, float to)
{
    return std::uniform_real_distribution<float>(from, to)(m_random);
}

float PixelSnow::devicePixelRatio() const
{
    return window() ? float(window()->effectiveDevicePixelRatio()) : 1.0f;
}

void PixelSnow::buildPalette()
{
    // Brightness to colour: a soft curve, so dim far flakes still read, and the brightest cores
    // turn whiter than the snow colour, as if they caught the light.
    const float norm = 1.0f - std::exp(-2.2f);
    for (int i = 0; i < 256; ++i) {
        const float v = i / 255.0f;
        const float a = (1.0f - std::exp(-2.2f * v)) / norm;
        const float t = std::clamp((v - 0.7f) / 0.3f, 0.0f, 1.0f);
        const float white = t * t * (3.0f - 2.0f * t) * 0.6f;
        const auto channel = [&](int c) {
            return int(std::lround((c / 255.0f * (1.0f - white) + white) * a * 255.0f));
        };
        m_palette[i] = qRgba(channel(m_color.red()), channel(m_color.green()), channel(m_color.blue()), int(std::lround(a * 255.0f)));
    }
}

void PixelSnow::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    if (newGeometry.size() != oldGeometry.size()) {
        layout();
    }
}

void PixelSnow::itemChange(ItemChange change, const ItemChangeData &value)
{
    QQuickItem::itemChange(change, value);
    if (change == ItemDevicePixelRatioHasChanged || change == ItemSceneChange) {
        layout();
    }
}

void PixelSnow::layout()
{
    const float ratio = devicePixelRatio();
    m_cell = std::max(1, int(std::lround(m_cellSize * ratio)));
    const int columns = width() > 0 ? int(std::ceil(width() * ratio / m_cell)) : 0;
    const int rows = height() > 0 ? int(std::ceil(height() * ratio / m_cell)) : 0;
    if (columns == m_columns && rows == m_rows) {
        return;
    }
    m_columns = columns;
    m_rows = rows;
    m_pile.assign(size_t(columns), 0.0f);
    m_flakes.clear();
    m_image = columns > 0 && rows > 0 ? QImage(columns, rows, QImage::Format_ARGB32_Premultiplied) : QImage();
    populate();
    paint();
}

void PixelSnow::populate()
{
    if (m_columns <= 0 || m_rows <= 0) {
        m_flakes.clear();
        return;
    }
    // One flake for about every 1150 square logical pixels at full density.
    const auto target = size_t(std::clamp(width() * height() * m_density / 1150.0, 0.0, double(MaxFlakes)));
    while (m_flakes.size() < target) {
        Flake flake;
        spawn(flake, false);
        m_flakes.push_back(flake);
    }
    m_flakes.resize(target);
}

void PixelSnow::spawn(Flake &flake, bool atTop)
{
    float pick = uniform(0.0f, 1.0f);
    flake.layer = Layers - 1;
    for (int layer = 0; layer < Layers; ++layer) {
        if (pick < Share[size_t(layer)]) {
            flake.layer = layer;
            break;
        }
        pick -= Share[size_t(layer)];
    }
    const int size = sprites()[size_t(flake.layer)][0].size;
    flake.shape = uniform(0.0f, 1.0f) < 0.5f ? 0 : 1;
    flake.x = uniform(-8.0f, m_columns + 8.0f);
    flake.y = atTop ? -size - uniform(0.0f, 14.0f) : uniform(-float(size), float(m_rows));
    flake.vx = 0;
    flake.vy = Fall[size_t(flake.layer)] * devicePixelRatio() / m_cell;
    flake.phase = uniform(0.0f, 6.2832f);
    flake.rate = uniform(0.5f, 1.4f);
    flake.spark = uniform(0.0f, 100.0f);
    flake.drift = uniform(0.75f, 1.25f);
    flake.reveal = atTop ? -1.0f : uniform(0.0f, 1.0f);
}

void PixelSnow::tick()
{
    if (m_columns <= 0 || m_rows <= 0) {
        return;
    }
    const float dt = std::min(0.05f, m_clock.restart() / 1000.0f);
    m_time += dt;
    m_intro = std::min(1.0f, m_intro + dt / IntroSeconds);
    simulate(dt);
    settle(dt);
    paint();
    update();
}

void PixelSnow::simulate(float dt)
{
    const float toCells = devicePixelRatio() / m_cell;
    const float ease = 1.0f - std::exp(-dt * 2.0f);
    for (Flake &flake : m_flakes) {
        const int layer = flake.layer;
        const int size = sprites()[size_t(layer)][0].size;
        // Near flakes feel the wind more than far ones, and swing wider as they fall.
        const float near = (layer + 1) / float(Layers);
        const float sway = std::sin(m_time * flake.rate + flake.phase) * (4.0f + layer * 5.0f);
        const float targetX = (float(m_wind) * 44.0f * (0.55f + 0.45f * near) + sway) * flake.drift * toCells;
        const float targetY = Fall[size_t(layer)] * flake.drift * toCells;
        flake.vx += (targetX - flake.vx) * ease;
        flake.vy += (targetY - flake.vy) * ease;
        flake.x += flake.vx * dt;
        flake.y += flake.vy * dt;

        if (layer >= LandingLayer) {
            const int column = int(flake.x + size / 2);
            if (column >= 0 && column < m_columns) {
                const float surface = m_rows - m_pile[size_t(column)];
                if (flake.y + size / 2 >= surface && m_pile[size_t(column)] > 0.3f) {
                    // The flake joins the drift, spread a little to each side.
                    const int reach = layer - 1;
                    for (int k = -reach; k <= reach; ++k) {
                        const int at = column + k;
                        if (at >= 0 && at < m_columns) {
                            m_pile[size_t(at)] += (0.3f + 0.12f * layer) * (1.0f - std::abs(k) / float(reach + 1));
                        }
                    }
                    spawn(flake, true);
                    continue;
                }
            }
        }
        if (flake.y > m_rows + 10) {
            spawn(flake, true);
        }
        if (flake.x < -10) {
            flake.x += m_columns + 20;
        } else if (flake.x > m_columns + 10) {
            flake.x -= m_columns + 20;
        }
    }
}

void PixelSnow::settle(float dt)
{
    if (m_pile.empty()) {
        return;
    }
    const float cap = std::max(4.0f, m_rows * 0.07f);
    // The drift grows slowly into low dunes...
    const float grow = 0.35f * dt * float(0.4 + m_density);
    for (int i = 0; i < m_columns; ++i) {
        const float dune = 0.6f + 0.4f * std::sin(i * 0.05f + std::sin(i * 0.017f) * 2.0f) * std::sin(i * 0.023f + 1.1f);
        if (m_pile[size_t(i)] < cap * dune) {
            m_pile[size_t(i)] += grow * (0.5f + dune);
        }
    }
    // ...whose slopes slide until no step is steeper than one snow pixel...
    for (int pass = 0; pass < 2; ++pass) {
        for (int k = 0; k + 1 < m_columns; ++k) {
            const int i = pass == 0 ? k : m_columns - 2 - k;
            const float step = m_pile[size_t(i)] - m_pile[size_t(i + 1)];
            if (std::abs(step) > 1.0f) {
                const float move = (std::abs(step) - 1.0f) * 0.5f * (step > 0 ? 1.0f : -1.0f);
                m_pile[size_t(i)] -= move;
                m_pile[size_t(i + 1)] += move;
            }
        }
    }
    // ...and never pile higher than a few percent of the screen.
    for (float &height : m_pile) {
        height = std::max(0.0f, height - std::max(0.0f, height - cap) * 0.7f * dt);
    }
}

void PixelSnow::plot(int x, int y, float intensity)
{
    if (x < 0 || y < 0 || x >= m_columns || y >= m_rows || intensity <= 0.0f) {
        return;
    }
    const QRgb color = m_palette[std::clamp(int(intensity * 255.0f + 0.5f), 0, 255)];
    auto *pixel = reinterpret_cast<QRgb *>(m_image.scanLine(y)) + x;
    // Overlapping flakes keep the brighter pixel.
    if (qAlpha(color) > qAlpha(*pixel)) {
        *pixel = color;
    }
}

void PixelSnow::stamp(const Flake &flake)
{
    const Sprite &s = sprites()[size_t(flake.layer)][size_t(flake.shape)];
    float light = Light[size_t(flake.layer)];
    // Now and then a flake glints.
    const float glint = std::pow(std::max(0.0f, std::sin(m_time * 0.85f + flake.spark)), 50.0f) * 0.4f;
    light = std::min(1.0f, light * (0.85f + glint));
    if (flake.reveal >= 0.0f && m_intro < 1.0f) {
        // The snow starts from the top of the screen.
        const float shown = std::clamp((m_intro * 1.8f - flake.y / m_rows - flake.reveal * 0.3f) / 0.3f, 0.0f, 1.0f);
        light *= shown * shown;
    }
    if (light <= 0.0f) {
        return;
    }
    const int left = int(std::floor(flake.x)) - s.size / 2;
    const int top = int(std::floor(flake.y)) - s.size / 2;
    for (int y = 0; y < s.size; ++y) {
        for (int x = 0; x < s.size; ++x) {
            const float v = s.cells[size_t(y * s.size + x)];
            if (v > 0.0f) {
                plot(left + x, top + y, light * v);
            }
        }
    }
}

void PixelSnow::paint()
{
    if (m_image.isNull()) {
        return;
    }
    m_image.fill(Qt::transparent);
    // Far flakes, then the drift in front of them, then the near flakes that land on it.
    for (const Flake &flake : m_flakes) {
        if (flake.layer < LandingLayer) {
            stamp(flake);
        }
    }
    const quint32 now = quint32(m_time * 1.2f);
    for (int column = 0; column < m_columns; ++column) {
        const int height = std::min(m_rows, int(std::lround(m_pile[size_t(column)])));
        for (int row = 0; row < height; ++row) {
            const int below = height - row; // 1 on the crest
            float intensity;
            if (below == 1) {
                intensity = 0.95f;
            } else {
                // Darker deeper down, in three dithered steps.
                const int y = m_rows - 1 - row;
                const float shade = std::clamp((below - 1) / 8.0f, 0.0f, 1.0f) * 3.0f;
                const float threshold = (Bayer[size_t((y & 3) * 4 + (column & 3))] + 0.5f) / 16.0f;
                const float step = std::floor(shade) + (shade - std::floor(shade) > threshold ? 1.0f : 0.0f);
                intensity = 0.82f - step * 0.13f;
            }
            // A few cells near the top sparkle, a different few each moment.
            if (below <= 3 && mix(quint32(column), quint32(row), now + (mix(quint32(row), quint32(column), 7) & 7)) % 1000 < 6) {
                intensity = 1.0f;
            }
            plot(column, m_rows - 1 - row, intensity * float(m_intro));
        }
    }
    for (const Flake &flake : m_flakes) {
        if (flake.layer >= LandingLayer) {
            stamp(flake);
        }
    }
    m_imageChanged = true;
}

QSGNode *PixelSnow::updatePaintNode(QSGNode *old, UpdatePaintNodeData *data)
{
    Q_UNUSED(data)
    auto *node = static_cast<QSGSimpleTextureNode *>(old);
    if (m_image.isNull() || !window()) {
        delete node;
        return nullptr;
    }
    if (!node) {
        node = new QSGSimpleTextureNode;
        node->setOwnsTexture(true); // and so deletes the previous frame's texture when given a new one
        node->setFiltering(QSGTexture::Nearest);
        m_imageChanged = true;
    }
    if (m_imageChanged) {
        node->setTexture(window()->createTextureFromImage(m_image, QQuickWindow::TextureHasAlphaChannel));
        m_imageChanged = false;
    }
    const float ratio = devicePixelRatio();
    node->setRect(QRectF(0, 0, m_columns * m_cell / ratio, m_rows * m_cell / ratio));
    return node;
}
