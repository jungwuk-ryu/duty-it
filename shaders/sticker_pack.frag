#version 460 core
#include <flutter/runtime_effect.glsl>

// A small pack that a new sticker comes out of: a clear bag with a card on
// top, a silver pouch, or one of printed paper. How its film is folded was
// worked out before and is read from a picture; the light on it is not, so it
// wanders while the pack is tilted.
//
// Everything is measured in widths of the pack.

precision highp float;

uniform vec2 uAt;      // Where the pack begins on what is drawn to.
uniform float uWide;   // A width, in pixels.
uniform float uKind;   // 0 clear, 1 silver, 2 paper.
uniform float uPiece;  // 0 what is behind the sticker, 1 before it, 2 torn off.
uniform float uTorn;   // How far across it is torn.
uniform float uOpen;   // How wide the mouth gapes.
uniform vec2 uTilt;
uniform vec3 uRoom;    // The colour of the table.
uniform vec4 uGoods;   // Middle and size of the sticker in it.
uniform float uLight;  // 1 by day, less by night.

uniform sampler2D uFilm;
uniform sampler2D uFrosted;
uniform sampler2D uPrint;

out vec4 fragColor;

const float cardHigh = .25;

float random(float n) { return fract(sin(n * 127.1) * 43758.5453); }

float noise(float x) {
  float i = floor(x);
  float f = fract(x);
  return mix(random(i), random(i + 1.), f * f * (3. - 2. * f));
}

float grain(vec2 p) {
  return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

// A lamp with straight sides, seen in the film.
float lamp(vec2 at, vec2 middle, float turn, vec2 reach, float soft) {
  float c = cos(turn);
  float s = sin(turn);
  vec2 d = at - middle;
  d = abs(vec2(d.x * c + d.y * s, d.y * c - d.x * s));
  vec2 e = smoothstep(reach + soft, reach - soft, d);
  return e.x * e.y;
}

float glow(vec2 at, vec2 middle, float reach) {
  vec2 d = at - middle;
  return exp(-dot(d, d) / (2. * reach * reach));
}

// The lamps over a clear bag, as its film shows them at [at].
float lamps(vec2 at, vec2 held) {
  vec2 lean = vec2(texture(uFilm, at).r, texture(uFilm, at + vec2(0., 1. / 3.)).r);
  lean = (lean - .502) * 2.;
  vec2 mirror = 2. * lean * sqrt(max(1. - dot(lean, lean), .04)) + held;
  return lamp(mirror, vec2(-.60, -.60), .78, vec2(.30, .17), .05) +
      .85 * lamp(mirror, vec2(.74, -.36), .2, vec2(.08, .50), .04) +
      .70 * lamp(mirror, vec2(.08, .82), 0., vec2(.5, .07), .05) +
      .55 * lamp(mirror, vec2(-.86, .22), 0., vec2(.06, .30), .04);
}

void main() {
  vec2 p = FlutterFragCoord().xy / uWide - uAt;
  float soft = .5 / uWide;
  bool isClear = uKind < .5;
  bool isSilver = uKind > .5 && uKind < 1.5;
  bool isPaper = uKind > 1.5;
  bool isBack = uPiece < .5;
  bool isStrip = uPiece > 1.5;

  float filmFrom = isClear ? cardHigh - .012 : 0.;
  float filmHigh = isClear ? 847. / 768. : 948. / 768.;

  // Paper tears in fibres, film in a smooth line.
  float rough = isPaper
      ? (noise(p.x * 26.) - .5) * .022 + (noise(p.x * 90.) - .5) * .008
      : (noise(p.x * 14.) - .5) * .010 + (noise(p.x * 47.) - .5) * .003;
  float tear = (isClear ? cardHigh + .035 : .135) + rough;
  float gone = smoothstep(uTorn + .004, uTorn - .004, p.x);

  float bend = 0.;
  if (isStrip) {
    // What is torn already is bent up towards the one who pulls.
    float off = max(uTorn - p.x, 0.);
    float lift = off * off * .17;
    bend = off * .34;
    p.y += lift;
  }

  // Which part of it this piece is.
  float bow = 4. * clamp(p.x, 0., 1.) * clamp(1. - p.x, 0., 1.);
  bow = pow(bow, .8) * uOpen;
  float lip = tear + bow * .045;
  float part = 1.;
  if (isBack) {
    part = smoothstep(-soft, soft, p.y - tear + bow * .050);
  } else if (isStrip) {
    part = smoothstep(soft, -soft, p.y - tear) * (uTorn > 0. ? 1. : 0.);
  } else {
    part = mix(1., smoothstep(-soft, soft, p.y - lip), gone);
  }
  if (part <= 0.) {
    fragColor = vec4(0.);
    return;
  }

  // How the film lies here.
  vec2 on = vec2(p.x, (p.y - filmFrom) / filmHigh);
  vec3 lean = vec3(0., 0., 1.);
  float high = 0.;
  float there = 0.;
  vec2 flat_ = vec2(.502);
  if (on.x > 0. && on.x < 1. && on.y > 0. && on.y < 1.) {
    vec2 at = vec2(on.x, clamp(on.y, .002, .998) / 3.);
    float right = texture(uFilm, at).r;
    float down = texture(uFilm, at + vec2(0., 1. / 3.)).r;
    float body = texture(uFilm, at + vec2(0., 2. / 3.)).r;
    flat_ = vec2(right, down);
    lean.xy = (flat_ - .502) * 2.;
    // The picture knows too few steps for a broad, soft dent.
    if (!isClear) {
      lean.xy += (vec2(grain(p * uWide * 3.), grain(p * uWide * 3. + 7.)) - .5) * .020;
    }
    there = smoothstep(.08, .26, body);
    high = clamp((body - .35) / .65, 0., 1.);
  }

  // The seam of a pouch is pressed into ridges, and cut in a zigzag.
  if (!isClear) {
    float seam = smoothstep(.062, .052, p.y);
    lean.xy *= 1. - .8 * seam;
    lean.y += seam * sin(p.y * 6.2832 / .0115) * .34;
    float zig = abs(fract(p.x * 30.) - .5) * 2.;
    there *= smoothstep(-soft, soft, p.y - .004 - zig * .014);
  }

  // The lips curve away once it is open.
  if (!isBack && !isStrip) {
    lean.y -= uOpen * gone * .42 * exp(-max(p.y - lip, 0.) / .035);
  }
  lean.x += bend * .8;
  lean.z = sqrt(max(1. - dot(lean.xy, lean.xy), .04));
  vec2 mirror = 2. * lean.xy * lean.z + uTilt;

  vec3 color;
  float alpha = there;

  if (isBack) {
    // Into the pack it gets dark.
    float deep = smoothstep(-.06, .16, p.y - tear);
    vec3 inner = isSilver ? vec3(.80, .81, .84)
        : isPaper ? vec3(.97, .955, .93) : mix(vec3(1.), uRoom, .35);
    color = inner * mix(.93, isClear ? .84 : .48, deep);
    color += glow(mirror, vec2(-.3, -.4), .35) * .05;
  } else if (isClear) {
    // The sticker shows through, milky.
    vec2 to = p - lean.xy * .050;
    vec2 in_ = (to - uGoods.xy) / uGoods.zw + .5;
    vec4 goods = vec4(0.);
    if (in_.x > 0. && in_.x < 1. && in_.y > 0. && in_.y < 1.) {
      goods = texture(uFrosted, in_);
    }
    vec3 milk = mix(uRoom, vec3(1.), .46);
    color = milk * (1. - .10 * (1. - high));
    color = color * (1. - goods.a * .80) + goods.rgb * .80;
    // Steep film is thicker to look through.
    float steep = 1. - lean.z;
    color *= 1. - .55 * steep;
    color -= .16 * lamp(mirror, vec2(.40, .46), .6, vec2(.34, .10), .10);
    color -= .10 * lamp(mirror, vec2(-.20, .55), -.3, vec2(.20, .08), .08);
    // Folds are finer than a pixel in places, so it is looked at four times.
    vec2 step_ = vec2(.28, .28 / 3. / filmHigh) / uWide;
    vec2 at = vec2(on.x, clamp(on.y, .004, .996) / 3.);
    vec2 held = uTilt + 2. * (lean.xy - (flat_ - .502) * 2.);
    float shine = .25 * (lamps(at + step_, held) + lamps(at - step_, held) +
        lamps(at + step_ * vec2(1., -1.), held) +
        lamps(at + step_ * vec2(-1., 1.), held));
    // A faint veil of light over the flat of it.
    shine += .10 * lamp(mirror + (p - .5) * .5, vec2(-.16, -.20), .7,
        vec2(.5, .09), .05);
    color += shine * .62;
    // The welded sides.
    float side = min(on.x, 1. - on.x);
    color += .10 * smoothstep(.030, .022, side) * smoothstep(.0, .016, side);
  } else if (isSilver) {
    float v = .70;
    v += .36 * glow(mirror, vec2(-.34, -.46), .30);
    v += .26 * glow(mirror, vec2(.56, .22), .20);
    v += .20 * glow(mirror, vec2(-.72, .26), .14);
    v += .16 * glow(mirror, vec2(.02, .16), .12);
    v -= .30 * glow(mirror, vec2(.26, -.34), .22);
    v -= .22 * glow(mirror, vec2(-.28, .50), .24);
    v -= .12 * glow(mirror, vec2(-.10, -.10), .10);
    v += .30 * lamp(mirror, vec2(-.30, -.52), .5, vec2(.22, .06), .07);
    color = vec3(v * .985, v * .99, v);
    // A label is stuck on it.
    vec4 label = texture(uPrint, clamp(p / vec2(1., 1.24), 0., 1.));
    // The table is in it, and a hint of all colours.
    color = mix(color, color * uRoom * 1.06,
        .14 + .34 * smoothstep(-.1, .7, mirror.y));
    vec3 hues = .5 + .5 * cos(6.2832 *
        (dot(mirror, vec2(.9, .55)) + p.y * .22 + vec3(0., .33, .67)));
    color += (hues - .5) * .040;
    color *= .992 + .016 * grain(p * uWide * .5);
    float day = dot(lean, normalize(vec3(-.42, -.58, 1.)));
    color = color * (1. - label.a) + label.rgb * (.34 + .84 * day);
  } else {
    vec3 print = texture(uPrint, clamp(p / vec2(1., 1.24), 0., 1.)).rgb;
    float day = dot(lean, normalize(vec3(-.42, -.58, 1.)));
    color = print * (.58 + .42 * smoothstep(-.30, 1.02, day));
    // Where it was folded the print is worn.
    vec2 near = on + vec2(.006, .005);
    float fold = clamp(length(vec2(
        texture(uFilm, vec2(near.x, clamp(near.y, .002, .998) / 3.)).r,
        texture(uFilm, vec2(near.x, clamp(near.y, .002, .998) / 3. + 1. / 3.)).r
      ) - flat_) * 3.2, 0., 1.) * there;
    color = mix(color, vec3(1.) * (.66 + .40 * day), fold * .30);
    color += .07 * glow(mirror, vec2(-.34, -.46), .30);
    color *= .982 + .036 * grain(p * uWide * .6);
  }

  if (isClear && !isBack) {
    // The card that is folded over the top.
    float card = smoothstep(soft, -soft, p.y - cardHigh);
    color *= 1. - .26 * exp(-max(p.y - cardHigh, 0.) / .010) * (1. - card);
    color *= 1. - .10 * exp(-max(p.y - cardHigh, 0.) / .045) * (1. - card);
    float round_ = length(max(abs(p - vec2(.5, cardHigh * .5)) -
        vec2(.5, cardHigh * .5) + .012, 0.)) - .012;
    float body = smoothstep(soft, -soft, p.y < .05 ? round_ : abs(p.x - .5) - .5);
    vec4 print = texture(uPrint, clamp(p / vec2(1., cardHigh), 0., 1.));
    vec3 paper = vec3(.995) - .035 * (p.y / cardHigh) + .03 * uTilt.x;
    paper = mix(paper, paper * uRoom, .10);
    paper = paper * (1. - print.a) + print.rgb;
    paper *= .990 + .016 * grain(p * uWide * .7);
    // Light along the fold on top and the cut below.
    paper += .05 * smoothstep(.012, .0, p.y);
    paper -= .07 * smoothstep(cardHigh - .008, cardHigh, p.y);
    vec2 h = p - vec2(.5, .056);
    float hole = length(h) - .024;
    float open = smoothstep(soft, -soft, hole);
    vec3 through = uRoom * (.80 + .12 * smoothstep(-.02, .02, h.y));
    paper = mix(paper, through, open);
    paper += .06 * smoothstep(soft * 2., 0., abs(hole - soft * 2.)) *
        step(0., h.y);
    color = mix(color, paper, card);
    alpha = mix(there, body, card);
  }

  // Along the tear.
  if (!isBack) {
    float from = isStrip ? tear - p.y : p.y - lip;
    float torn = isStrip ? 1. : gone;
    if (isPaper) {
      float fibre = .010 + .010 * noise(p.x * 60.);
      color = mix(color, vec3(.99, .98, .965),
          torn * smoothstep(fibre, fibre * .55, from));
    } else {
      color += torn * .32 * smoothstep(.007, .0, from);
    }
    color *= 1. - bend * .30;
  }

  color = clamp(color, 0., 1.) * uLight;
  alpha *= part;
  fragColor = vec4(color * alpha, alpha);
}
