// Gentle movement for Yura's picture: her skirt swings with her steps and
// her hair flows (more while walking, a soft breeze while standing).
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;      // size the picture is drawn at
uniform float uTime;     // seconds
uniform float uWalk;     // 0 standing .. 1 walking
uniform float uPhase;    // step cycle 0..1 (two steps per cycle)
uniform float uHairSide; // 0: hair on both sides (facing you), 1: hair flowing behind (to the left)
uniform sampler2D uTex;

out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy / uSize;
  float tau = 6.2831853;

  // Skirt and coat below the hips.
  float hip = 0.5;
  float k = clamp((p.y - hip) / (1.0 - hip), 0.0, 1.0);
  float dx = uWalk * 0.016 * sin(uPhase * tau * 2.0 + p.y * 7.0) * pow(k, 1.3);
  dx += (1.0 - uWalk) * 0.0035 * sin(uTime * 1.2 + p.y * 11.0) * pow(k, 1.6);

  // Hair.
  float side = mix(smoothstep(0.12, 0.3, abs(p.x - 0.5)), smoothstep(0.52, 0.2, p.x), uHairSide);
  float band = smoothstep(0.06, 0.22, p.y) * smoothstep(0.82, 0.5, p.y);
  float hair = side * band;
  float flow = sin(uTime * (1.6 + 2.6 * uWalk) + p.y * 13.0 + p.x * 4.0);
  dx += hair * (0.003 + 0.009 * uWalk) * flow;
  float dy = hair * 0.003 * sin(uTime * 2.1 + p.x * 9.0);

  fragColor = texture(uTex, vec2(p.x - dx, p.y - dy));
}
