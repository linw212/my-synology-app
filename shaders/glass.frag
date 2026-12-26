#include <flutter/runtime_effect.glsl>

// The engine supplies the actual backdrop and its physical dimensions.
uniform vec2 uSize;
uniform float uRadius;
uniform float uScale;
uniform sampler2D uBackdrop;
out vec4 fragColor;

vec4 readGlass(vec2 p) {
  vec2 uv = clamp(p / uSize, vec2(0.001), vec2(0.999));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop,uv);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 halfSize = uSize * 0.5;
  float r = min(uRadius, min(halfSize.x,halfSize.y));
  vec2 v = p - halfSize;
  vec2 nearest = clamp(v, -halfSize+r, halfSize-r);
  vec2 outward = v-nearest;
  float len = length(outward);
  float d = max(0.0, r-len);
  vec2 normal = outward / max(len, 0.001);
  // Rounded glass bevel. Refract only the perimeter so text stays crisp.
  float bevel = 1.0 - smoothstep(0.0,min(17.0*uScale,r),d);
  vec2 shift = normal * bevel * bevel * min(19.0*uScale,r);
  vec2 source = p-shift;
  vec4 center = readGlass(source);
  vec3 rgb = min(vec3(center.a), vec3(readGlass(source - 0.06*shift).r,
                  center.g, readGlass(source + 0.06*shift).b));
  float specular = pow(abs(dot(normal, vec2(0.6,0.8))), 5.0);
  float shine = exp(-d/(1.7*uScale))*(0.20+0.57*specular);
  rgb *= 1.0-0.092*bevel;
  fragColor = vec4(mix(rgb,vec3(1.0),shine),mix(center.a,1.0,shine));
}
