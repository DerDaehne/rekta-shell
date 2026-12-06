// SPDX-License-Identifier: MIT
#include "blurbehind.h"

#include "core/region.h"
#include "core/rendertarget.h"
#include "core/renderviewport.h"
#include "effect/effecthandler.h"
#include "effect/effectwindow.h"
#include "opengl/glframebuffer.h"
#include "opengl/glshader.h"
#include "opengl/glshadermanager.h"
#include "opengl/gltexture.h"
#include "opengl/glvertexbuffer.h"
#include "scene/borderradius.h"

#include <QFile>
#include <QMatrix4x4>
#include <QVector2D>
#include <QVector4D>

#include <algorithm>
#include <initializer_list>
#include <utility>

namespace KWin
{

static QByteArray source(const QString &name)
{
    QFile file(QStringLiteral(":/rekta-fadeback/shaders/") + name);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

// Two triangles over `position`, sampling from `from` at its top left corner to `to` at its bottom right one.
static void quad(std::vector<GLVertex2D> &vertices, const RectF &position, const QPointF &from, const QPointF &to)
{
    for (const auto [right, bottom] : std::initializer_list<std::pair<bool, bool>>{
             {false, false}, {true, false}, {true, true}, {false, false}, {true, true}, {false, true}}) {
        vertices.push_back(GLVertex2D{
            .position = QVector2D(right ? position.right() : position.left(), bottom ? position.bottom() : position.top()),
            .texcoord = QVector2D(right ? to.x() : from.x(), bottom ? to.y() : from.y()),
        });
    }
}

static void drawTriangles(const std::vector<GLVertex2D> &vertices)
{
    GLVertexBuffer *buffer = GLVertexBuffer::streamingBuffer();
    buffer->reset();
    buffer->setVertices(vertices);
    buffer->render(GL_TRIANGLES);
}

// Half as large, at least a texel.
static QSize halved(const QSize &size)
{
    return QSize(std::max(1, size.width() / 2), std::max(1, size.height() / 2));
}

// The far corner of the part of a level that holds the copy, in its texture's coordinates.
static QPointF farCorner(const GLTexture &texture, const QSize &used)
{
    return QPointF(qreal(used.width()) / texture.width(), qreal(used.height()) / texture.height());
}

BlurBehind::BlurBehind(int passes, qreal offset)
    : m_passes(passes)
    , m_offset(offset)
{
}

BlurBehind::~BlurBehind() = default;

void BlurBehind::paintOn(LogicalOutput *screen)
{
    m_screen = screen;
}

// The copy lies at the start of each level, the bottom left in GL's terms; the blit takes its rects from the top.
void BlurBehind::draw(const RenderTarget &target, const RenderViewport &viewport, const RectF &frame,
                      const BorderRadius &radius, const Region &deviceRegion, qreal strength)
{
    const Rect copied = frame.toAlignedRect().intersected(viewport.renderRect().toAlignedRect());
    const bool repainted = deviceRegion.intersects(viewport.mapToDeviceCoordinatesAligned(copied));
    if (!(strength > 0) || !repainted || !load()) {
        return;
    }
    std::vector<Level> *levels = scratch(target, viewport);
    if (!levels) {
        return;
    }
    std::vector<QSize> sizes{copied.size()};
    for (int i = 1; i <= m_passes; ++i) {
        sizes.push_back(halved(sizes.back()));
    }
    const Level &first = levels->front();
    const Rect start(0, first.texture->height() - copied.height(), copied.width(), copied.height());
    if (!first.framebuffer->blitFromRenderTarget(target, viewport, copied, start)) {
        return;
    }
    filter(*levels, sizes);
    fill(viewport, (*levels)[1], sizes[1], copied, frame, radius, deviceRegion, strength);
}

void BlurBehind::forget(LogicalOutput *screen)
{
    if (m_scratch.contains(screen)) {
        effects->makeOpenGLContextCurrent();
        m_scratch.erase(screen);
    }
}

void BlurBehind::forgetAll()
{
    if (!m_scratch.empty()) {
        effects->makeOpenGLContextCurrent();
        m_scratch.clear();
    }
}

// Once: a shader that does not build leaves the windows without blur, said once.
bool BlurBehind::load()
{
    if (m_loaded || m_broken) {
        return m_loaded;
    }
    m_down = shader(QStringLiteral("down.frag"), QByteArray());
    m_up = shader(QStringLiteral("up.frag"), QByteArray());
    m_onScreen = shader(QStringLiteral("up.frag"), QByteArrayLiteral("#define ON_SCREEN\n"));
    m_broken = m_passes < 1 || !m_down.program || !m_up.program || !m_onScreen.program;
    if (m_broken) {
        const char *why = m_passes < 1 ? "the Rekta module gives no passes" : "its shaders did not build";
        qWarning("rekta-fadeback: no blur behind see-through windows: %s", why);
        return false;
    }
    m_frame = m_onScreen.program->uniformLocation("frame");
    m_radii = m_onScreen.program->uniformLocation("radii");
    m_strength = m_onScreen.program->uniformLocation("strength");
    m_loaded = true;
    return true;
}

BlurBehind::Shader BlurBehind::shader(const QString &fragment, const QByteArray &defines) const
{
    Shader shader;
    const QByteArray vertex = source(QStringLiteral("blur.vert"));
    shader.program = ShaderManager::instance()->generateCustomShader(ShaderTrait::MapTexture, vertex, defines + source(fragment));
    if (shader.program) {
        shader.projection = shader.program->uniformLocation("projection");
        shader.halfTexel = shader.program->uniformLocation("halfTexel");
        shader.offset = shader.program->uniformLocation("offset");
        shader.copied = shader.program->uniformLocation("copied");
    }
    return shader;
}

// One set per screen, made in the screen's logical size and the format it is drawn in, and made anew when either
// changes. Level 0 holds the copy, each level after it half of the one before.
std::vector<BlurBehind::Level> *BlurBehind::scratch(const RenderTarget &target, const RenderViewport &viewport)
{
    const QSize size = viewport.renderRect().toAlignedRect().size();
    const GLenum format = target.texture() ? target.texture()->internalFormat() : GL_RGBA8;
    std::vector<Level> &levels = m_scratch[m_screen];
    const GLTexture *first = levels.empty() ? nullptr : levels.front().texture.get();
    const bool fits = first && first->size() == size && first->internalFormat() == format;
    if (fits) {
        return &levels;
    }
    levels.clear();
    for (QSize levelSize = size; int(levels.size()) <= m_passes; levelSize = halved(levelSize)) {
        Level level;
        level.texture = GLTexture::allocate(format, levelSize);
        if (!level.texture) {
            levels.clear();
            return nullptr;
        }
        level.texture->setFilter(GL_LINEAR);
        level.texture->setWrapMode(GL_CLAMP_TO_EDGE);
        level.framebuffer = std::make_unique<GLFramebuffer>(level.texture.get());
        if (!level.framebuffer->valid()) {
            levels.clear();
            return nullptr;
        }
        levels.push_back(std::move(level));
    }
    return &levels;
}

// Halved `passes` times into the levels after the copy, then doubled back up to the first of them; the last pass up
// goes on screen.
void BlurBehind::filter(std::vector<Level> &levels, const std::vector<QSize> &sizes) const
{
    glDisable(GL_BLEND);
    for (int i = 1; i <= m_passes; ++i) {
        pass(m_down, levels[i - 1], sizes[i - 1], levels[i], sizes[i]);
    }
    for (int i = m_passes; i > 1; --i) {
        pass(m_up, levels[i], sizes[i], levels[i - 1], sizes[i - 1]);
    }
}

// A level's texture is upright in GL's terms: its rows count up from the bottom, as the projection's do.
void BlurBehind::pass(const Shader &shader, const Level &from, const QSize &fromSize, const Level &to,
                      const QSize &toSize) const
{
    QMatrix4x4 projection;
    projection.ortho(0, to.texture->width(), 0, to.texture->height(), -1, 1);
    std::vector<GLVertex2D> vertices;
    quad(vertices, RectF(QPointF(), toSize), QPointF(), farCorner(*from.texture, fromSize));
    GLFramebuffer::pushFramebuffer(to.framebuffer.get());
    use(shader, from, fromSize, projection);
    drawTriangles(vertices);
    ShaderManager::instance()->popShader();
    GLFramebuffer::popFramebuffer();
}

// The parts of `deviceRegion` within the copy, in the pixels the viewport projects: the screens' logical space times
// its scale. The top of the copy samples the top of the level, which lies at its far end.
void BlurBehind::fill(const RenderViewport &viewport, const Level &from, const QSize &fromSize, const Rect &copied,
                      const RectF &frame, const BorderRadius &radius, const Region &deviceRegion, qreal strength) const
{
    const QPointF fromDevice = viewport.scaledRenderRect().topLeft() - viewport.renderOffset();
    const RectF onScreen = RectF(copied).scaled(viewport.scale());
    const QPointF far = farCorner(*from.texture, fromSize);
    const auto sampled = [&](const QPointF &at) {
        return QPointF((at.x() - onScreen.left()) / onScreen.width() * far.x(),
                       (onScreen.bottom() - at.y()) / onScreen.height() * far.y());
    };
    std::vector<GLVertex2D> vertices;
    for (const Rect &clip : deviceRegion.rects()) {
        const RectF part = RectF(clip).translated(fromDevice).intersected(onScreen);
        if (!part.isEmpty()) {
            quad(vertices, part, sampled(part.topLeft()), sampled(part.bottomRight()));
        }
    }
    if (vertices.empty()) {
        return;
    }
    const RectF deviceFrame = frame.scaled(viewport.scale());
    const BorderRadius deviceRadius = radius.scaled(viewport.scale());
    use(m_onScreen, from, fromSize, viewport.projectionMatrix());
    GLShader *program = m_onScreen.program.get();
    const QPointF centre = deviceFrame.center();
    program->setUniform(m_frame, QVector4D(centre.x(), centre.y(), deviceFrame.width() / 2, deviceFrame.height() / 2));
    program->setUniform(m_radii, QVector4D(deviceRadius.topLeft(), deviceRadius.topRight(), deviceRadius.bottomRight(),
                                           deviceRadius.bottomLeft()));
    program->setUniform(m_strength, float(std::min<qreal>(strength, 1)));
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    drawTriangles(vertices);
    glDisable(GL_BLEND);
    ShaderManager::instance()->popShader();
}

// Binds the shader and the level it samples, which holds the copy only in its first `fromSize` texels.
void BlurBehind::use(const Shader &shader, const Level &from, const QSize &fromSize, const QMatrix4x4 &projection) const
{
    ShaderManager::instance()->pushShader(shader.program.get());
    const QSizeF texels = from.texture->size();
    shader.program->setUniform(shader.projection, projection);
    shader.program->setUniform(shader.halfTexel, QVector2D(0.5 / texels.width(), 0.5 / texels.height()));
    shader.program->setUniform(shader.offset, m_offset);
    shader.program->setUniform(shader.copied, QVector4D(0.5 / texels.width(), 0.5 / texels.height(),
                                                        (fromSize.width() - 0.5) / texels.width(),
                                                        (fromSize.height() - 0.5) / texels.height()));
    from.texture->bind();
}

} // namespace KWin
