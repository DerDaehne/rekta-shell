// SPDX-License-Identifier: MIT
// Every pass of the blur behind see-through windows: a position in the target's pixels, and where it samples.
uniform mat4 projection;

in vec4 position;
in vec4 texcoord;

out vec2 uv;
out vec2 at;

void main()
{
    uv = texcoord.st;
    at = position.xy;
    gl_Position = projection * position;
}
