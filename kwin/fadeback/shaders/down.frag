// SPDX-License-Identifier: MIT
// A pass down of the dual filter of "Bandwidth-Efficient Rendering" (SIGGRAPH 2015), to half the size: the four
// texels about the pixel's centre weighted four times, and one tap on each diagonal, `offset` half texels out.
uniform sampler2D source;
uniform vec2 halfTexel;
uniform float offset;
// The part of the source that holds the copy, as the least and the greatest coordinates to sample: what lies beyond is
// left from another window.
uniform vec4 copied;

in vec2 uv;

out vec4 fragColor;

vec4 tap(vec2 halfTexels)
{
    return texture(source, clamp(uv + halfTexels * offset * halfTexel, copied.xy, copied.zw));
}

void main()
{
    vec4 diagonals = tap(vec2(-1.0, -1.0)) + tap(vec2(1.0, -1.0)) + tap(vec2(-1.0, 1.0)) + tap(vec2(1.0, 1.0));
    fragColor = (tap(vec2(0.0)) * 4.0 + diagonals) / 8.0;
}
