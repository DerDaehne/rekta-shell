// SPDX-License-Identifier: MIT
#pragma once

namespace KWin
{

// The window data by which rekta-reflow tells rekta-fadeback where it draws a window that glides, a QRectF in the
// screens' space, so that a see-through one keeps its blur on the way: empty while it only takes the window's picture off
// screen or keeps a new one out of sight, none at rest. KWin's own roles count up from 1.
static constexpr int GlidingBoxRole = 0x7265666c;

} // namespace KWin
