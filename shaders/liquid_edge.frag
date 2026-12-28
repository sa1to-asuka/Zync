#include <flutter/runtime_effect.glsl>
uniform vec2 u_size;
uniform float u_radius;
uniform float u_density;
uniform sampler2D u_texture_input;
out vec4 frag_color;

void main() {
  vec2 position = FlutterFragCoord().xy;
#ifdef IMPELLER_TARGET_OPENGLES
  position.y = u_size.y - position.y;
#endif
  vec2 halfSize = u_size * 0.5;
  vec2 p = position - halfSize;
  float radius = min(u_radius, min(halfSize.x, halfSize.y));
  vec2 q = abs(p) - halfSize + radius;
  vec2 corner = max(q, vec2(0.0));
  float distanceToEdge = radius - length(corner) - min(max(q.x, q.y), 0.0);
  vec2 normal = sign(p) * (length(corner) > 0.001 ? normalize(corner) :
      (q.x > q.y ? vec2(1.0,0.0) : vec2(0.0,1.0)));
  float d = max(distanceToEdge / u_density, 0.0);
  float edge = 1.0 - smoothstep(0.0, 12.0, d);
  vec2 displacement = normal * edge * u_density / u_size;
  vec2 uv = position / u_size - displacement * 6.5;
  vec4 base = texture(u_texture_input, uv);
  if (edge > 0.0) {
    base.r = texture(u_texture_input, uv - displacement * 0.85).r;
    base.b = texture(u_texture_input, uv + displacement * 0.85).b;
    float sheen = abs(dot(normal, vec2(0.6, 0.8)));
    float rim = 1.0 - smoothstep(0.0, 2.5, abs(d - 1.4));
    base.rgb = mix(base.rgb, vec3(0.89, 0.98, 1.0) * base.a, rim * sheen * 0.55);
  }
  frag_color = base;
}