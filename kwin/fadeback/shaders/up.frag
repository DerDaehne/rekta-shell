// SPDX-License-Identifier: MIT
// A pass up of the dual filter of "Bandwidth-Efficient Rendering" (SIGGRAPH 2015), to twice the size: one tap on
// each axis `offset` whole texels out, and one on each diagonal half as far at twice the weight. ON_SCREEN draws the
// last pass into the window's frame with its rounded corners, as much as `strength` of it.
uniform sampler2D source;
uniform vec2 halfTexel;
uniform float offset;
// The part of the source that holds the copy, as the least and the greatest coordinates to sample.
uniform vec4 copied;
#ifdef ON_SCREEN
// The frame's centre and half its size, and its corners' radii from the top left clockwise, in the screen's pixels.
uniform vec4 frame;
uniform vec4 radii;
uniform float strength;
#endif

in vec2 uv;
in vec2 at;

out vec4 fragColor;

vec4 tap(vec2 halfTexels)
{
    return texture(source, clamp(uv + halfTexels * offset * halfTexel, copied.xy, copied.zw));
}

vec4 upsampled()
{
    vec4 axes = tap(vec2(-2.0, 0.0)) + tap(vec2(2.0, 0.0)) + tap(vec2(0.0, -2.0)) + tap(vec2(0.0, 2.0));
    vec4 diagonals = tap(vec2(-1.0, -1.0)) + tap(vec2(1.0, -1.0)) + tap(vec2(-1.0, 1.0)) + tap(vec2(1.0, 1.0));
    return (axes + diagonals * 2.0) / 12.0;
}

#ifdef ON_SCREEN
// How much of the pixel lies in the frame: its distance from the rounded box, signed, smoothed over one pixel. The
// screen's y runs down, so a negative y is the top.
float inFrame()
{
    vec2 p = at - frame.xy;
    float radius = p.x < 0.0 ? (p.y < 0.0 ? radii.x : radii.w) : (p.y < 0.0 ? radii.y : radii.z);
    vec2 beyondCorner = abs(p) - frame.zw + vec2(radius);
    float outside = length(max(beyondCorner, 0.0)) + min(max(beyondCorner.x, beyondCorner.y), 0.0) - radius;
    return clamp(0.5 - outside, 0.0, 1.0);
}
#endif

void main()
{
#ifdef ON_SCREEN
    fragColor = upsampled() * (inFrame() * strength);
#else
    fragColor = upsampled();
#endif
}
