// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Vanguard OS

#include "shadow.h"

#include <QImage>
#include <QPainter>
#include <QPainterPath>
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

namespace Vanguard
{
namespace
{
// Three box blurs in a row are close to a Gaussian blur (Kovesi, "Fast almost-Gaussian filtering").
std::array<int, 3> boxRadii(qreal sigma)
{
    const qreal ideal = std::sqrt(12 * sigma * sigma / 3 + 1);
    int lower = int(std::floor(ideal));
    if (lower % 2 == 0) {
        --lower;
    }
    const int upper = lower + 2;
    const qreal m = std::round((12 * sigma * sigma - 3 * lower * lower - 12 * lower - 9) / (-4.0 * lower - 4));
    std::array<int, 3> radii{};
    for (int i = 0; i < 3; ++i) {
        radii[i] = ((i < m ? lower : upper) - 1) / 2;
    }
    return radii;
}

// One box-blur pass over a single-channel image, along rows (stride 1) or columns (stride width).
void boxPass(const std::vector<float> &in, std::vector<float> &out, int width, int height, int radius, bool horizontal)
{
    const int lines = horizontal ? height : width;
    const int length = horizontal ? width : height;
    const int step = horizontal ? 1 : width;
    const float scale = 1.0f / float(2 * radius + 1);
    for (int line = 0; line < lines; ++line) {
        const int start = horizontal ? line * width : line;
        float sum = 0;
        for (int i = -radius; i <= radius; ++i) {
            sum += in[start + std::clamp(i, 0, length - 1) * step];
        }
        for (int i = 0; i < length; ++i) {
            out[start + i * step] = sum * scale;
            sum += in[start + std::min(i + radius + 1, length - 1) * step];
            sum -= in[start + std::max(i - radius, 0) * step];
        }
    }
}

void gaussianBlur(std::vector<float> &alpha, int width, int height, qreal sigma)
{
    std::vector<float> scratch(alpha.size());
    for (int radius : boxRadii(sigma)) {
        boxPass(alpha, scratch, width, height, radius, true);
        boxPass(scratch, alpha, width, height, radius, false);
    }
}
}

std::shared_ptr<KDecoration3::DecorationShadow> makeShadow(qreal cornerRadius, std::initializer_list<ShadowLayer> layers)
{
    // How far the softest layer reaches past the window edge.
    qreal reach = 0;
    for (const ShadowLayer &layer : layers) {
        reach = std::max(reach, 3 * layer.blur + std::abs(layer.offsetY));
    }
    const int pad = int(std::ceil(reach)) + 1;
    // A stand-in window big enough that its rounded corners and blur never meet in the middle,
    // so the middle row and column can be stretched to any window size.
    const int box = int(std::ceil(2 * (cornerRadius + reach))) + 1;
    const int size = box + 2 * pad;
    const QRectF window(pad, pad, box, box);

    std::vector<float> total(size_t(size) * size, 0.0f);
    for (const ShadowLayer &layer : layers) {
        QImage shape(size, size, QImage::Format_Alpha8);
        shape.fill(0);
        {
            QPainter painter(&shape);
            painter.setRenderHint(QPainter::Antialiasing);
            painter.setPen(Qt::NoPen);
            painter.setBrush(Qt::black);
            painter.drawRoundedRect(window.translated(0, layer.offsetY), cornerRadius, cornerRadius);
        }
        std::vector<float> alpha(size_t(size) * size);
        for (int y = 0; y < size; ++y) {
            const uchar *row = shape.constScanLine(y);
            for (int x = 0; x < size; ++x) {
                alpha[size_t(y) * size + x] = row[x] / 255.0f;
            }
        }
        gaussianBlur(alpha, size, size, layer.blur);
        // Layers stack like semi-transparent sheets.
        for (size_t i = 0; i < total.size(); ++i) {
            const float a = alpha[i] * float(layer.opacity);
            total[i] = total[i] + a - total[i] * a;
        }
    }

    QImage texture(size, size, QImage::Format_ARGB32_Premultiplied);
    for (int y = 0; y < size; ++y) {
        auto *row = reinterpret_cast<QRgb *>(texture.scanLine(y));
        for (int x = 0; x < size; ++x) {
            row[x] = qRgba(0, 0, 0, qBound(0, int(std::lround(total[size_t(y) * size + x] * 255)), 255));
        }
    }

    // Cut the window's own area out (slightly inset, so no gap shows at fractional scales).
    {
        QPainter painter(&texture);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setPen(Qt::NoPen);
        painter.setBrush(Qt::black);
        painter.setCompositionMode(QPainter::CompositionMode_DestinationOut);
        painter.drawRoundedRect(window.adjusted(1, 1, -1, -1), cornerRadius, cornerRadius);
    }

    auto shadow = std::make_shared<KDecoration3::DecorationShadow>();
    shadow->setPadding(QMarginsF(pad, pad, pad, pad));
    shadow->setInnerShadowRect(QRectF(size / 2.0, size / 2.0, 1, 1));
    shadow->setShadow(texture);
    return shadow;
}
}
