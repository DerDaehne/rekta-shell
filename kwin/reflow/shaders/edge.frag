// SPDX-License-Identifier: MIT
// The average colour along the four edges of a rectangle in a picture, for a target of one texel.
uniform sampler2D sampler;
// Left, bottom, right and top, in the picture's coordinates.
uniform vec4 edge;

in vec2 texcoord0;

out vec4 fragColor;

const int steps = 64;

void main()
{
    vec4 sum = vec4(0.0);
    for (int i = 0; i < steps; ++i) {
        vec2 along = mix(edge.xy, edge.zw, (float(i) + 0.5) / float(steps));
        sum += texture(sampler, vec2(along.x, edge.y)) + texture(sampler, vec2(along.x, edge.w));
        sum += texture(sampler, vec2(edge.x, along.y)) + texture(sampler, vec2(edge.z, along.y));
    }
    fragColor = sum / float(4 * steps);
}
