// SPDX-License-Identifier: MIT
#pragma once

#include "core/rect.h"

#include <QByteArray>
#include <QSize>
#include <QString>

#include <memory>
#include <unordered_map>
#include <vector>

class QMatrix4x4;

namespace KWin
{

class BorderRadius;
class GLFramebuffer;
class GLShader;
class GLTexture;
class LogicalOutput;
class Region;
class RenderTarget;
class RenderViewport;

// What lies behind a see-through window, blurred as the shell's glass is: the dual filter of Marius Bjørge's
// "Bandwidth-Efficient Rendering" (SIGGRAPH 2015), written from that talk. A copy of what lies behind the window's
// frame is halved `passes` times and doubled back, each tap `offset` half texels out, and the last pass fills the
// frame with its rounded corners.
//
// The scratch textures are one set per screen, in its size, which every window shares: nothing of an earlier frame
// stays in them. So whoever draws with it has the screen repaint all of a blurred window with any part of it, and
// nothing over the window hide from KWin what lies under it.
//
// ponytail: each screen blurs only what it shows itself, so where a window lies over the boundary of two screens what
// lies behind it does not blur across that boundary. Should that show, copy from the other screen's last frame too.
class BlurBehind
{
public:
    BlurBehind(int passes, qreal offset);
    ~BlurBehind();

    // The screen whose frame is being painted, until the next.
    void paintOn(LogicalOutput *screen);
    // Under the frame where it is drawn, in the logical space, within `deviceRegion`; `strength` 0 is none of it.
    void draw(const RenderTarget &target, const RenderViewport &viewport, const RectF &frame, const BorderRadius &radius,
              const Region &deviceRegion, qreal strength);
    void forget(LogicalOutput *screen);
    void forgetAll();

private:
    struct Level {
        std::unique_ptr<GLTexture> texture;
        std::unique_ptr<GLFramebuffer> framebuffer;
    };
    struct Shader {
        std::unique_ptr<GLShader> program;
        int projection = -1;
        int halfTexel = -1;
        int offset = -1;
        int copied = -1;
    };

    bool load();
    Shader shader(const QString &fragment, const QByteArray &defines) const;
    std::vector<Level> *scratch(const RenderTarget &target, const RenderViewport &viewport);
    void filter(std::vector<Level> &levels, const std::vector<QSize> &sizes) const;
    void pass(const Shader &shader, const Level &from, const QSize &fromSize, const Level &to, const QSize &toSize)
        const;
    void fill(const RenderViewport &viewport, const Level &from, const QSize &fromSize, const Rect &copied,
              const RectF &frame, const BorderRadius &radius, const Region &deviceRegion, qreal strength) const;
    void use(const Shader &shader, const Level &from, const QSize &fromSize, const QMatrix4x4 &projection) const;

    const int m_passes;
    const float m_offset;
    LogicalOutput *m_screen = nullptr;
    std::unordered_map<LogicalOutput *, std::vector<Level>> m_scratch;
    Shader m_down;
    Shader m_up;
    Shader m_onScreen;
    int m_frame = -1;
    int m_radii = -1;
    int m_strength = -1;
    bool m_loaded = false;
    bool m_broken = false;
};

} // namespace KWin
