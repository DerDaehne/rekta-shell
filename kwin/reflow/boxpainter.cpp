// SPDX-License-Identifier: MIT
#include "boxpainter.h"

#include "core/colorspace.h"
#include "core/output.h"
#include "core/pixelgrid.h"
#include "core/region.h"
#include "core/rendertarget.h"
#include "core/renderviewport.h"
#include "effect/effect.h"
#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "opengl/eglcontext.h"
#include "opengl/glframebuffer.h"
#include "opengl/glshader.h"
#include "opengl/glshadermanager.h"
#include "opengl/glvertexbuffer.h"
#include "window.h"

#include <QFile>
#include <QMatrix4x4>
#include <QVector2D>
#include <QVector4D>

#include <algorithm>
#include <array>
#include <cmath>
#include <initializer_list>
#include <utility>
#include <vector>

namespace KWin
{

// How far inside the content's edge its colour is read, in the screens' space: past a hairline a program draws there.
static constexpr qreal pastHairline = 2;

static constexpr ShaderTraits pictureTraits = ShaderTrait::MapTexture | ShaderTrait::Modulate | ShaderTrait::TransformColorspace;

// Two triangles over `to`, sampling `from` of a texture of `size`, both in pixels from the top left.
static void quad(std::vector<GLVertex2D> &vertices, const RectF &to, const RectF &from, const QSizeF &size)
{
    if (to.isEmpty()) {
        return;
    }
    for (const auto [right, bottom] : std::initializer_list<std::pair<bool, bool>>{
             {false, false}, {true, false}, {true, true}, {false, false}, {true, true}, {false, true}}) {
        const QPointF at(right ? from.right() : from.left(), bottom ? from.bottom() : from.top());
        vertices.push_back(GLVertex2D{
            .position = QVector2D(right ? to.right() : to.left(), bottom ? to.bottom() : to.top()),
            .texcoord = QVector2D(at.x() / size.width(), 1 - at.y() / size.height()),
        });
    }
}

// Where the lines that part a frame of `length` and the shadow around it lie: the shadow's outer edge, the frame's, and
// the end of the corner on either side.
static std::array<qreal, 6> cuts(qreal before, qreal corner, qreal length, qreal after)
{
    return {-before, 0, corner, length - corner, length, length + after};
}

// The parts of the shadow around the box, from those around the frame in the picture: the corners as they are, the sides
// between them stretched along the edge.
static void shadow(std::vector<GLVertex2D> &vertices, const BoxPicture &picture, const QSizeF &box, qreal scale)
{
    const QSizeF size = picture.texture->size();
    const Rect &frame = picture.frame;
    const qreal corner = std::min({picture.reach * picture.scale, frame.width() / 2.0, frame.height() / 2.0,
                                   box.width() / scale / 2, box.height() / scale / 2});
    const auto fromX = cuts(frame.left(), corner, frame.width(), size.width() - frame.right());
    const auto fromY = cuts(frame.top(), corner, frame.height(), size.height() - frame.bottom());
    const auto toX = cuts(frame.left() * scale, corner * scale, box.width(), (size.width() - frame.right()) * scale);
    const auto toY = cuts(frame.top() * scale, corner * scale, box.height(), (size.height() - frame.bottom()) * scale);
    for (int part = 0; part < 25; ++part) {
        const int x = part % 5;
        const int y = part / 5;
        const bool around = x == 0 || x == 4 || y == 0 || y == 4;
        if (around) {
            const RectF from(QPointF(fromX[x], fromY[y]), QPointF(fromX[x + 1], fromY[y + 1]));
            quad(vertices, RectF(QPointF(toX[x], toY[y]), QPointF(toX[x + 1], toY[y + 1])), from.translated(frame.topLeft()), size);
        }
    }
}

// The bare triangle a round corner of the last picture leaves at `corner`, where the box goes on beyond it, towards the
// inside by `x` and `y` (each 1 or -1).
static void bareCorner(std::vector<GLVertex2D> &vertices, const QPointF &corner, qreal radius, int x, int y)
{
    // As far as a circle's tangent at 45° lets it reach along each side.
    const qreal leg = radius * (2 - std::sqrt(2.0));
    for (const QPointF &at : {corner, corner + QPointF(x * leg, 0), corner + QPointF(0, y * leg)}) {
        vertices.push_back(GLVertex2D{.position = QVector2D(at), .texcoord = QVector2D(0, 0)});
    }
}

static void bareCorners(std::vector<GLVertex2D> &vertices, const QSizeF &picture, const QSizeF &box, const BorderRadius &radius)
{
    const bool wider = box.width() > picture.width();
    const bool higher = box.height() > picture.height();
    if (wider) {
        bareCorner(vertices, QPointF(picture.width(), 0), radius.topRight(), -1, 1);
    }
    if (higher) {
        bareCorner(vertices, QPointF(0, picture.height()), radius.bottomLeft(), 1, -1);
    }
    if ((wider && box.height() >= picture.height()) || (higher && box.width() >= picture.width())) {
        bareCorner(vertices, QPointF(picture.width(), picture.height()), radius.bottomRight(), -1, -1);
    }
}

static void drawTexture(GLTexture *texture, const std::vector<GLVertex2D> &vertices, const Region &clip)
{
    if (vertices.empty()) {
        return;
    }
    const bool clipping = clip != Region::infinite();
    if (clipping) {
        glEnable(GL_SCISSOR_TEST);
    }
    texture->bind();
    GLVertexBuffer *buffer = GLVertexBuffer::streamingBuffer();
    buffer->reset();
    buffer->setVertices(vertices);
    buffer->render(clip, GL_TRIANGLES, clipping);
    if (clipping) {
        glDisable(GL_SCISSOR_TEST);
    }
}

// Both shaders are built as the effect loads: the first frame of a glide would come late for it.
BoxPainter::BoxPainter()
{
    if (!EglContext::currentContext()) {
        qWarning("rekta-reflow: windows jump to their places: there is no GL context");
        return;
    }
    QFile source(QStringLiteral(":/rekta-reflow/shaders/edge.frag"));
    if (source.open(QIODevice::ReadOnly)) {
        m_edge = ShaderManager::instance()->generateCustomShader(ShaderTrait::MapTexture, QByteArray(), source.readAll());
    }
    if (!m_edge) {
        qWarning("rekta-reflow: windows jump to their places: its shader did not build");
    }
    ShaderManager::instance()->shader(pictureTraits);
}

BoxPainter::~BoxPainter() = default;

bool BoxPainter::take(BoxPicture &picture, EffectWindow *w, const RectF &shown) const
{
    const qreal scale = w->screen()->scale();
    const RectF frame = w->frameGeometry();
    const RectF expanded = w->expandedGeometry();
    const QMarginsF margins(std::max(0.0, frame.left() - expanded.left()), std::max(0.0, frame.top() - expanded.top()),
                            std::max(0.0, expanded.right() - frame.right()), std::max(0.0, expanded.bottom() - frame.bottom()));
    const RectF area = snapToPixels(shown.grownBy(margins), scale);
    std::unique_ptr<GLTexture> texture = m_edge ? GLTexture::allocate(GL_RGBA8, (area.size() * scale).toSize()) : nullptr;
    if (!texture) {
        return false;
    }
    texture->setFilter(GL_LINEAR);
    texture->setWrapMode(GL_CLAMP_TO_EDGE);
    GLFramebuffer buffer(texture.get());
    RenderTarget target(&buffer);
    WindowPaintData data;
    data += shown.topLeft() - w->pos();
    GLFramebuffer::pushFramebuffer(&buffer);
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    const bool drawn = effects->drawWindow(target, RenderViewport(area, scale, target, QPoint()), w,
                                           Effect::PAINT_WINDOW_TRANSFORMED | Effect::PAINT_WINDOW_TRANSLUCENT, Region::infinite(), data);
    GLFramebuffer::popFramebuffer();
    if (!drawn) {
        return false;
    }
    picture.texture = std::move(texture);
    picture.frame = shown.translated(-area.topLeft()).scaled(scale).rounded();
    picture.radius = w->window()->borderRadius();
    picture.size = shown.size();
    picture.reach = std::max({margins.left(), margins.top(), margins.right(), margins.bottom()});
    picture.scale = scale;
    if (!picture.colour) {
        picture.colour = edgeColour(picture, w->contentsRect());
    }
    return picture.colour != nullptr;
}

// `content` lies in the frame, without the title bar KWin draws. ponytail: a program that draws its own has it in its
// content, and only the program knows where.
std::unique_ptr<GLTexture> BoxPainter::edgeColour(const BoxPicture &picture, const RectF &content) const
{
    std::unique_ptr<GLTexture> colour = GLTexture::allocate(GL_RGBA8, QSize(1, 1));
    if (!colour) {
        return nullptr;
    }
    const QSizeF size = picture.texture->size();
    const RectF edge = content.adjusted(pastHairline, pastHairline, -pastHairline, -pastHairline).scaled(picture.scale).translated(picture.frame.topLeft());
    GLFramebuffer buffer(colour.get());
    GLFramebuffer::pushFramebuffer(&buffer);
    ShaderManager::instance()->pushShader(m_edge.get());
    QMatrix4x4 projection;
    projection.ortho(0, 1, 1, 0, -1, 1);
    m_edge->setUniform(GLShader::Mat4Uniform::ModelViewProjectionMatrix, projection);
    m_edge->setUniform("edge", QVector4D(edge.left() / size.width(), 1 - edge.bottom() / size.height(),
                                         edge.right() / size.width(), 1 - edge.top() / size.height()));
    std::vector<GLVertex2D> texel;
    quad(texel, RectF(0, 0, 1, 1), RectF(0, 0, 1, 1), QSizeF(1, 1));
    glDisable(GL_BLEND);
    drawTexture(picture.texture.get(), texel, Region::infinite());
    ShaderManager::instance()->popShader();
    GLFramebuffer::popFramebuffer();
    return colour;
}

void BoxPainter::draw(const RenderTarget &target, const RenderViewport &viewport, const Region &deviceRegion,
                      const QMatrix4x4 &matrix, const BoxPicture &picture, const QSizeF &box, bool withPicture,
                      qreal opacity, qreal brightness) const
{
    const qreal scale = viewport.scale() / picture.scale;
    const QSizeF size(std::round(box.width() * viewport.scale()), std::round(box.height() * viewport.scale()));
    const QSizeF whole = QSizeF(picture.frame.size()) * scale;
    const QSizeF kept = withPicture ? whole.boundedTo(size) : QSizeF(0, 0);
    std::vector<GLVertex2D> pictured;
    shadow(pictured, picture, size, scale);
    quad(pictured, RectF(QPointF(0, 0), kept), RectF(QPointF(picture.frame.topLeft()), kept / scale), picture.texture->size());
    std::vector<GLVertex2D> coloured;
    quad(coloured, RectF(kept.width(), 0, size.width() - kept.width(), kept.height()), RectF(0, 0, 1, 1), QSizeF(1, 1));
    quad(coloured, RectF(0, kept.height(), size.width(), size.height() - kept.height()), RectF(0, 0, 1, 1), QSizeF(1, 1));
    if (withPicture) {
        bareCorners(coloured, whole, size, picture.radius.scaled(viewport.scale()));
    }

    GLShader *shader = ShaderManager::instance()->pushShader(pictureTraits);
    const float light = opacity * brightness;
    shader->setUniform(GLShader::Mat4Uniform::ModelViewProjectionMatrix, matrix);
    shader->setUniform(GLShader::Vec4Uniform::ModulationConstant, QVector4D(light, light, light, opacity));
    shader->setColorspaceUniforms(ColorDescription::sRGB, target.colorDescription(), RenderingIntent::Perceptual);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    const Region clip = deviceRegion == Region::infinite() ? deviceRegion : viewport.transform().map(deviceRegion, target.transformedSize());
    drawTexture(picture.texture.get(), pictured, clip);
    drawTexture(picture.colour.get(), coloured, clip);
    glDisable(GL_BLEND);
    ShaderManager::instance()->popShader();
}

} // namespace KWin
