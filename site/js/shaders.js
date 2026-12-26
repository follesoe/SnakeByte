/** The four shaders of the monitor. Every pass draws one triangle that covers the whole target. */

export const VERTEX = `#version 300 es
out vec2 uv;
void main() {
  uv = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.;
  gl_Position = vec4(uv * 2. - 1., 0, 1);
}`;

const HEAD = `#version 300 es
precision highp float;
in vec2 uv;
out vec4 result;
uniform sampler2D first, second, third;
// the light of a spot is the sum of the four channels
float light(sampler2D image, vec2 at) { return dot(texture(image, at), vec4(1)); }
`;

/** first: the picture now. second: the phosphor one frame ago. */
export const PHOSPHOR = `${HEAD}
uniform vec4 decay, weights;
uniform bool traps;
uniform int field;
uniform float gain;
void main() {
  float beam = texture(first, uv).r;
  beam *= beam;
  vec4 before = texture(second, uv);
  // interlaced: the beam only visits every other line
  if (field > -2) beam *= (int(uv.y * 400.) & 1) == field ? gain : 0.;
  result = traps
    ? before * decay + beam * weights * (1. - decay)
    : vec4(max(beam, before.r * decay.r - .0008), 0, 0, 0);
}`;

export const BLUR = `${HEAD}
uniform vec2 direction;
void main() {
  float sum = 0., total = 0.;
  for (int i = -6; i <= 6; i++) {
    float weight = exp(-float(i * i) / 9.);
    vec2 at = uv + direction * float(i);
    float inside = step(0., min(min(at.x, at.y), min(1. - at.x, 1. - at.y)));
    sum += light(first, at) * weight * inside;
    total += weight;
  }
  result = vec4(max(sum / total, 0.), 0, 0, 0);
}`;

/** first: the phosphor. second and third: the same, blurred a little and a lot. */
export const GLASS = `${HEAD}
uniform float glow, scanLines, curve, brightness, linePixels;

float dots(float x, float row) {
  vec2 at = vec2(x, (row + .5) / 400.), next = vec2(.55 / 800., 0);
  return max(0., light(first, at) * .6 + light(first, at + next) * .2 + light(first, at - next) * .2);
}

void main() {
  // the glass shows 183 x 140 mm; the picture itself is 150 x 120 mm in the middle of it
  vec2 glass = uv * 2. - 1.;
  vec2 picture = glass * (1. + curve * vec2(glass.y * glass.y * .035, glass.x * glass.x * .05));
  picture /= vec2(150. / 183., 120. / 140.);
  vec2 at = picture * .5 + .5;
  vec2 edge = smoothstep(vec2(0), vec2(.004), at) * smoothstep(vec2(0), vec2(.004), 1. - at);
  at.y = 1. - at.y;

  // scan lines: a soft beam on each line, a little wider where it is brighter
  float y = at.y * 400., row = floor(y), beam = 0.;
  for (float i = -1.; i <= 1.; i++) {
    float level = dots(at.x, row + i), away = y - (row + i + .5), width = mix(.30, .46, level);
    beam += level * exp(-away * away / (2. * width * width));
  }
  float even = max(0., light(first, at));
  float spot = mix(even, beam * 1.12, scanLines * smoothstep(1.6, 3., linePixels)) * edge.x * edge.y;

  // light spreading inside the glass
  vec2 beyond = max(abs(picture) - 1., 0.);
  float away = beyond.x + beyond.y;
  float halo = texture(second, at).r * .42 * exp(-60. * away) + texture(third, at).r * .6 * exp(-22. * away);

  vec3 green = vec3(.045, 1., .13);
  vec3 colour = green * (spot + halo * glow) * brightness;
  colour += vec3(.35, .25, .35) * pow(spot, 3.) * .35 * brightness;

  // the room's light on the glass, melting into the dark at the rim
  float middle = dot(glass, glass);
  float rim = pow(pow(abs(glass.x), 6.) + pow(abs(glass.y), 6.), 1. / 6.);
  colour += vec3(.003, .0065, .0039) * (1.25 - .4 * middle);
  colour *= (1. - .10 * middle) * (1. - smoothstep(.955, 1., rim));
  result = vec4(pow(clamp(colour, 0., 1.), vec3(1. / 2.2)), 1);
}`;
