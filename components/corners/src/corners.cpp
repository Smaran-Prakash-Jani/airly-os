/*
    SPDX-FileCopyrightText: 2026 Vanguard OS contributors

    SPDX-License-Identifier: GPL-3.0-or-later
*/

#include "corners.h"

#include "core/rendertarget.h"
#include "core/renderviewport.h"
#include "effect/effecthandler.h"
#include "opengl/glutils.h"

#include <KConfigGroup>
#include <KSharedConfig>

#include <QList>

#include <algorithm>
#include <cmath>

namespace Vanguard
{

// Each corner is a square of the radius's size. "fromCentre" runs from (0, 0) at the circle's
// centre (the square's inner corner) to (radius, radius) at the screen's corner, so whatever lies
// further than the radius from the centre is outside the curve and turns black.
static const QByteArray s_vertexSource = QByteArrayLiteral(R"(#version 140
uniform mat4 modelViewProjectionMatrix;
in vec2 position;
in vec2 texcoord;
out vec2 fromCentre;
void main()
{
    gl_Position = modelViewProjectionMatrix * vec4(position, 0.0, 1.0);
    fromCentre = texcoord;
}
)");

static const QByteArray s_fragmentSource = QByteArrayLiteral(R"(#version 140
uniform float radius;
in vec2 fromCentre;
out vec4 fragColor;
void main()
{
    // One pixel of soft edge, so the curve has no steps.
    float outside = clamp(length(fromCentre) - radius + 0.5, 0.0, 1.0);
    fragColor = vec4(0.0, 0.0, 0.0, outside);
}
)");

CornersEffect::CornersEffect()
{
    m_shader = ShaderManager::instance()->generateCustomShader(ShaderTrait::MapTexture, s_vertexSource, s_fragmentSource);
    if (!m_shader) {
        qWarning("Vanguard Corners: the corner shader did not compile");
        return;
    }
    m_matrixLocation = m_shader->uniformLocation("modelViewProjectionMatrix");
    m_radiusLocation = m_shader->uniformLocation("radius");
    reconfigure(ReconfigureAll);
}

CornersEffect::~CornersEffect() = default;

bool CornersEffect::supported()
{
    return effects->isOpenGLCompositing();
}

void CornersEffect::reconfigure(ReconfigureFlags)
{
    const KConfigGroup group = effects->config()->group(QStringLiteral("Effect-vanguard_corners"));
    m_radius = std::clamp(group.readEntry("Radius", 10.0), 0.0, 64.0);
    effects->addRepaintFull();
}

bool CornersEffect::isActive() const
{
    return m_shader && m_radius > 0;
}

bool CornersEffect::blocksDirectScanout() const
{
    // A full-screen game may go straight to the display, unpainted; it then shows square corners.
    return false;
}

bool CornersEffect::paintScreen(const RenderTarget &renderTarget, const RenderViewport &viewport, int mask, const Region &deviceRegion, LogicalOutput *screen)
{
    if (!effects->paintScreen(renderTarget, viewport, mask, deviceRegion, screen)) {
        return false;
    }

    const Rect area = viewport.scaledRenderRect();
    const float r = std::min<float>(std::round(m_radius * viewport.scale()), std::min(area.width(), area.height()) / 2.0f);
    if (r <= 0) {
        return true;
    }

    // Two triangles per corner. (cx, cy) is the screen's corner; (dx, dy) points into the screen.
    QList<GLVertex2D> vertices;
    vertices.reserve(24);
    auto corner = [&](float cx, float cy, float dx, float dy) {
        auto at = [&](float a, float b) {
            vertices.append(GLVertex2D{QVector2D(cx + dx * a, cy + dy * b), QVector2D(r - a, r - b)});
        };
        at(0, 0), at(r, 0), at(0, r);
        at(0, r), at(r, 0), at(r, r);
    };
    const float left = area.x();
    const float top = area.y();
    const float right = area.x() + area.width();
    const float bottom = area.y() + area.height();
    corner(left, top, 1, 1);
    corner(right, top, -1, 1);
    corner(left, bottom, 1, -1);
    corner(right, bottom, -1, -1);

    GLVertexBuffer *vbo = GLVertexBuffer::streamingBuffer();
    vbo->reset();
    vbo->setVertices(vertices);

    ShaderBinder binder(m_shader.get());
    m_shader->setUniform(m_matrixLocation, viewport.projectionMatrix());
    m_shader->setUniform(m_radiusLocation, r);

    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    vbo->render(GL_TRIANGLES);
    glDisable(GL_BLEND);
    return true;
}

} // namespace Vanguard

#include "moc_corners.cpp"
