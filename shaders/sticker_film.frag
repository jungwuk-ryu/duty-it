#version 460 core
#include <flutter/runtime_effect.glsl>

// The film over a bag of stickers, and nothing of what is behind it: how the
// lamps of the room shine in its folds while the phone is tilted. The folds
// are those of the clear bag that new stickers come in.

precision highp float;

uniform vec2 uSize;
uniform vec2 uHeld;    // Which way the phone is held.
uniform float uFoot;   // So high it is clear. Above, something is written.
uniform float uNight;  // 1 by night.

uniform sampler2D uFilm;

out vec4 fragColor;

// A lamp with straight sides, seen in the film.
float lamp(vec2 at, vec2 middle, float turn, vec2 reach, float soft) {
  float c = cos(turn);
  float s = sin(turn);
  vec2 d = at - middle;
  d = abs(vec2(d.x * c + d.y * s, d.y * c - d.x * s));
  vec2 e = smoothstep(reach + soft, reach - soft, d);
  return e.x * e.y;
}

float lamps(vec2 at) {
  return lamp(at, vec2(-.62, -.58), .78, vec2(.34, .13), .16) +
      .80 * lamp(at, vec2(.78, -.30), .2, vec2(.07, .52), .13) +
      .65 * lamp(at, vec2(.10, .86), 0., vec2(.52, .06), .13) +
      .55 * lamp(at, vec2(-.90, .30), 0., vec2(.05, .34), .11);
}

// How the film leans at [at], from side to side and up and down.
vec2 leaning(vec2 at) {
  return vec2(texture(uFilm, at).r, texture(uFilm, at + vec2(0., 1. / 3.)).r);
}

float grain(vec2 p) {
  return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453) - .5;
}

// A window, drawn out to a stripe.
float stripe(float at, float wide) {
  return smoothstep(wide, wide * .35, abs(at));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 on = p / uSize;
  vec2 at = vec2(on.x, clamp(on.y, .006, .994) / 3.);
  // The picture is drawn out to the size of a calendar, and its sharpest folds
  // would break up into steps.
  vec2 near = vec2(1.1 / 768., 1.1 / 2541.);
  vec2 lean = .25 * (leaning(at + near) + leaning(at - near) +
      leaning(at + vec2(near.x, -near.y)) + leaning(at - vec2(near.x, -near.y)));
  // It knows too few steps for a soft dent.
  lean = (lean - .502) * 2. + .014 * vec2(grain(p * 3.), grain(p * 3. + 7.));
  float fold = length(lean);

  // All of it is a little round, so that the light wanders over it.
  vec2 round_ = (on - .5) * vec2(.46, .62);
  vec2 held = vec2(uHeld.x, 1. - uHeld.y) * .55;
  vec2 all = clamp(lean + round_, -.9, .9);
  vec2 mirror = 2. * all * sqrt(max(1. - dot(all, all), .04)) + held;

  // Film takes the light apart a little.
  vec2 apart = vec2(.022, -.016);
  vec3 shine = vec3(
      lamps(mirror - apart), lamps(mirror), lamps(mirror + apart));

  float foot = smoothstep(uSize.y - uFoot, uSize.y - uFoot * .6, p.y);
  float folded = smoothstep(.05, .34, fold);
  float strong = mix(.14, .26, foot) + folded * mix(.10, .54, foot);
  strong *= mix(1., mix(.16, .62, foot), uNight);
  shine *= strong;

  // The windows of the room, across all that lies at the foot.
  float across = (p.x + (uSize.y - p.y) * .62) / uSize.x - .36 +
      uHeld.x * .85 + lean.x * .22;
  float glare = stripe(across, .060) + .55 * stripe(across - .098, .020) +
      .40 * stripe(across + .52, .034);
  shine += glare * foot * mix(.26, .13, uNight);

  // The side of a fold that is turned away from the light.
  float shade = clamp(dot(lean, vec2(.45, .75)), 0., 1.) *
      mix(.05, .20, foot) * mix(1., 1.3, uNight);

  float light = max(shine.r, max(shine.g, shine.b));
  float alpha = clamp(light + shade * (1. - light), 0., 1.);
  fragColor = vec4(min(shine, vec3(alpha)), alpha);
}
