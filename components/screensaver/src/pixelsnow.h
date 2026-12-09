// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QImage>
#include <QQuickItem>
#include <QTimer>

#include <random>
#include <vector>

// Pixel snow: flakes drawn as small pixel crystals on a coarse grid, in five depths (small, dim
// and slow far away; large, bright and quicker up close), swaying in the wind, with a drift of
// snow that builds up along the bottom of the screen. The snow is worked out on the CPU at grid
// size (a few hundred thousand cells) and shown scaled up without smoothing, so it stays crisp.
class PixelSnow : public QQuickItem
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool running READ running WRITE setRunning NOTIFY runningChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY colorChanged)
    // Size of one snow pixel, in logical pixels.
    Q_PROPERTY(qreal cellSize READ cellSize WRITE setCellSize NOTIFY cellSizeChanged)
    // How much snow falls, 0 to 1.
    Q_PROPERTY(qreal density READ density WRITE setDensity NOTIFY densityChanged)
    // Sideways wind, -1 (to the left) to 1 (to the right).
    Q_PROPERTY(qreal wind READ wind WRITE setWind NOTIFY windChanged)
    // Different screens get different snow.
    Q_PROPERTY(int seed READ seed WRITE setSeed NOTIFY seedChanged)

public:
    explicit PixelSnow(QQuickItem *parent = nullptr);

    bool running() const { return m_running; }
    void setRunning(bool running);
    QColor color() const { return m_color; }
    void setColor(const QColor &color);
    qreal cellSize() const { return m_cellSize; }
    void setCellSize(qreal size);
    qreal density() const { return m_density; }
    void setDensity(qreal density);
    qreal wind() const { return m_wind; }
    void setWind(qreal wind);
    int seed() const { return m_seed; }
    void setSeed(int seed);

Q_SIGNALS:
    void runningChanged();
    void colorChanged();
    void cellSizeChanged();
    void densityChanged();
    void windChanged();
    void seedChanged();

protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *data) override;
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    void itemChange(ItemChange change, const ItemChangeData &value) override;

private:
    struct Flake {
        float x = 0; // grid cells, top left of the screen
        float y = 0;
        float vx = 0; // cells per second
        float vy = 0;
        float phase = 0;
        float rate = 1;
        float spark = 0;
        float drift = 1;
        float reveal = -1; // < 0: always shown; else when it appears during the intro
        int layer = 0;
        int shape = 0;
    };

    void tick();
    void layout();
    void populate();
    void spawn(Flake &flake, bool atTop);
    void simulate(float dt);
    void settle(float dt);
    void paint();
    void stamp(const Flake &flake);
    void plot(int x, int y, float intensity);
    void buildPalette();
    float uniform(float from, float to);
    float devicePixelRatio() const;

    bool m_running = false;
    QColor m_color = QColor(238, 244, 255);
    qreal m_cellSize = 3;
    qreal m_density = 0.55;
    qreal m_wind = 0.2;
    int m_seed = 1;

    int m_cell = 3; // device pixels per snow pixel
    int m_columns = 0;
    int m_rows = 0;
    float m_time = 0;
    float m_intro = 0;
    std::vector<Flake> m_flakes;
    std::vector<float> m_pile; // height of the drift in each column, in cells
    QImage m_image;
    bool m_imageChanged = false;
    QRgb m_palette[256] = {};
    std::mt19937 m_random;
    QTimer m_timer;
    QElapsedTimer m_clock;
};
