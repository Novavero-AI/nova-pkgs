#version 450
#extension GL_GOOGLE_include_directive : require
#include "size.glsl"

void main() {
  vec2 corner = vec2(gl_VertexIndex & 1, gl_VertexIndex >> 1);
  gl_Position = vec4(corner * SIZE, 0.0, 1.0);
}
