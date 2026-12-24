// SPDX-License-Identifier: MIT
#pragma once

#include "core/rect.h"
#include "opengl/gltexture.h"
#include "scene/borderradius.h"

#include <QSize>

#include <memory>

class QMatrix4x4;

namespace KWin
{

class EffectWindow;
class GLShader;
class Region;
class RenderTarget;
class RenderViewport;

// A window as it was last seen, with its shadow, and the average colour along the edge of its content in one texel.
struct BoxPicture {
    std::unique_ptr<GLTexture> texture;
    std::unique_ptr<GLTexture> colour;
    // Where the window's frame lies in the texture, in its pixels from the top left.
    Rect frame;
    // The round corners KWin cuts the window off at, in the screens' space.
    BorderRadius radius;
    // The size of the frame in the screens' space.
    QSizeF size;
    // How far the picture reaches beyond the frame on its widest side, in the screens' space.
    qreal reach = 0;
    qreal scale = 1;
};

// Draws the box of a window that re-flows (motion.md:506–513): in the colour of its content, or with its last picture
// unscaled in it, cut off at the box, and with the window's shadow around it, of which only the straight parts stretch.
//
// ponytail: the box has square corners, also where the window's are round. Should that show, clip it as KWin's
// BorderRadius does.
class BoxPainter
{
public:
    BoxPainter();
    ~BoxPainter();

    // The window as it shows now, its frame at `shown` in the screens' space. A picture that has a colour keeps it.
    bool take(BoxPicture &picture, EffectWindow *w, const RectF &shown) const;
    // `matrix` takes pixels from the box's top left corner to the target; `box` is its size in the screens' space.
    void draw(const RenderTarget &target, const RenderViewport &viewport, const Region &deviceRegion,
              const QMatrix4x4 &matrix, const BoxPicture &picture, const QSizeF &box, bool withPicture, qreal opacity,
              qreal brightness) const;

private:
    std::unique_ptr<GLTexture> edgeColour(const BoxPicture &picture, const RectF &content) const;

    std::unique_ptr<GLShader> m_edge;
};

} // namespace KWin
