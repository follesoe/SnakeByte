/* Paints the pictures for the boxes and labels: paint SCENE WIDTH HEIGHT SAMPLES OUT.ppm [MASK.pgm]
 *
 * The mask is white where the snake and the apples are, so that they can reach out of the frame.
 * SCENE is tower (the Game Boy) or maze (the Mega Drive), or one of those with -wide, for the labels. Everything is a
 * distance field that rays are marched into. Then the picture gets dark outlines and is smeared into strokes, like the
 * airbrushed covers of the time.
 *
 * roof and coil are for the cover and the disc of the Xbox. By then covers came out of a computer, and it was allowed to
 * show: hard moonlight, wet stone that mirrors everything, and a glow around whatever shines.
 */
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, z; } V;
static V v(float x, float y, float z) { return (V){x, y, z}; }
static V add(V a, V b) { return v(a.x + b.x, a.y + b.y, a.z + b.z); }
static V sub(V a, V b) { return v(a.x - b.x, a.y - b.y, a.z - b.z); }
static V mul(V a, float s) { return v(a.x * s, a.y * s, a.z * s); }
static V had(V a, V b) { return v(a.x * b.x, a.y * b.y, a.z * b.z); }
static float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static float len(V a) { return sqrtf(dot(a, a)); }
static V norm(V a) { return mul(a, 1 / (len(a) + 1e-12f)); }
static V cross(V a, V b) { return v(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x); }
static V mix(V a, V b, float t) { return add(mul(a, 1 - t), mul(b, t)); }
static float clamp(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static float lerp(float a, float b, float t) { return a + (b - a) * t; }
static float step2(float a, float b, float x) { x = clamp((x - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); }
static float fract(float x) { return x - floorf(x); }
static float smin(float a, float b, float k) { float h = fmaxf(k - fabsf(a - b), 0) / k; return fminf(a, b) - h * h * k / 4; }
static float smax(float a, float b, float k) { return -smin(-a, -b, k); }
static V rgb(int c) { V a = v((c >> 16) / 255.f, (c >> 8 & 255) / 255.f, (c & 255) / 255.f); return v(powf(a.x, 2.2f), powf(a.y, 2.2f), powf(a.z, 2.2f)); }

/* --- Noise ------------------------------------------------------------------------------------------------- */

static float hash(int x, int y, int z) {
  unsigned h = (unsigned)x * 374761393u + (unsigned)y * 668265263u + (unsigned)z * 2147483647u;
  h = (h ^ h >> 13) * 1274126177u;
  return (float)((h ^ h >> 16) & 0xFFFFFF) / 16777215.f;
}
static float noise(V p) {
  int x = (int)floorf(p.x), y = (int)floorf(p.y), z = (int)floorf(p.z);
  float a = p.x - x, b = p.y - y, c = p.z - z;
  a = a * a * (3 - 2 * a), b = b * b * (3 - 2 * b), c = c * c * (3 - 2 * c);
  float r[2];
  for (int i = 0; i < 2; i++)
    r[i] = lerp(lerp(hash(x, y, z + i), hash(x + 1, y, z + i), a), lerp(hash(x, y + 1, z + i), hash(x + 1, y + 1, z + i), a), b);
  return lerp(r[0], r[1], c);
}
static float fbm(V p, int octaves) {
  float sum = 0, size = 0.5f;
  for (int i = 0; i < octaves; i++, size /= 2) sum += size * noise(p), p = add(mul(p, 2.03f), v(17.1f, 9.2f, 3.7f));
  return sum;
}

/* --- The scene --------------------------------------------------------------------------------------------- */

enum { NOTHING, SKIN, MOUTH, FANG, EYE, TONGUE, STONE, ROOF, WINDOW, APPLE, STALK, LEAF, ROCK, FLOOR };

typedef struct { V at; float radius, top, roof, turn; int crown; } Tower;
typedef struct { V at, size; float turn; } Box;
#define POINTS 640
#define CHUNK 16
static struct { V at, back, side, along; float r, s; } snake[POINTS];
static struct { V at; float r; } chunk[POINTS / CHUNK];
static Tower towers[16];
static Box boxes[80];
static int tower_count, box_count, is_maze, is_wide, is_cg, is_disc;
static V head, forward, up, right, apples[4];
static float head_size, apple_size[4], jaw, tilt, floor_level = -1e9f, taper = .2f;
static int apple_count;
static V eye, look;
static float zoom;
static float moon_x, moon_y, moon_r;
static V key_light, moon_light;

static float ellipsoid(V p, V r) {
  float a = len(v(p.x / r.x, p.y / r.y, p.z / r.z)), b = len(v(p.x / (r.x * r.x), p.y / (r.y * r.y), p.z / (r.z * r.z)));
  return a * (a - 1) / (b + 1e-9f);
}
static float cone(V p, V a, V b, float ra, float rb) {
  V ab = sub(b, a);
  float h = clamp(dot(sub(p, a), ab) / dot(ab, ab), 0, 1);
  return len(sub(sub(p, a), mul(ab, h))) - lerp(ra, rb, h);
}
static V tip(V p, float angle) { /* around the hinge of the jaw */
  float c = cosf(angle), s = sinf(angle);
  return v(p.x * c + p.y * s, -p.x * s + p.y * c, p.z);
}

/* The head, in units of the neck: x is forward, y up. */
static float head_field(V p, int *what) {
  V u = tip(p, tilt), l = tip(p, -jaw), m = v(u.x, u.y, fabsf(u.z)), n = v(l.x, l.y, fabsf(l.z));
  float d = smin(ellipsoid(sub(u, v(.25f, .2f, 0)), v(1.25f, .82f, 1.12f)), ellipsoid(sub(u, v(1.45f, .2f, 0)), v(1.2f, .5f, .74f)), .5f);
  d = smin(d, ellipsoid(sub(m, v(.95f, .68f, .58f)), v(.66f, .2f, .3f)), .22f);
  d = smin(d, ellipsoid(sub(m, v(.1f, -.05f, .75f)), v(.8f, .5f, .55f)), .35f);
  d = smax(d, -(ellipsoid(sub(m, v(1.04f, .44f, .92f)), v(.36f, .24f, .22f))), .1f);
  d = smax(d, -(len(sub(m, v(2.42f, .42f, .27f))) - .085f), .06f);
  float upper = smax(d, -(u.y + .12f + .05f * cosf(u.x * 2.2f)), .1f);
  float lower = smin(ellipsoid(sub(l, v(.95f, .02f, 0)), v(1.5f, .5f, .8f)), ellipsoid(sub(l, v(.2f, -.02f, 0)), v(.9f, .6f, 1.f)), .3f);
  lower = smax(lower, l.y + .1f - .05f * cosf(l.x * 2.f), .1f);
  float throat = ellipsoid(sub(p, v(-.1f, 0, 0)), v(.95f, .85f, .95f));
  float skin = fminf(smin(upper, throat, .25f), smin(lower, throat, .25f));
  int kind = u.y < -.07f && l.y > -.13f && p.x > .15f ? MOUTH : SKIN;
  float best = skin;
  float eyes = len(sub(m, v(1.02f, .43f, .7f))) - .3f;
  if (eyes < best) best = eyes, kind = EYE;
  float fangs = fminf(cone(m, v(2.02f, -.05f, .42f), v(1.86f, -.86f, .38f), .13f, .012f), cone(n, v(2.f, -.1f, .4f), v(1.95f, .3f, .38f), .09f, .01f));
  fangs = fminf(fangs, cone(m, v(1.6f, -.05f, .55f), v(1.55f, -.36f, .52f), .08f, .01f));
  if (fangs < best) best = fangs, kind = FANG;
  float tongue = fminf(cone(l, v(.4f, .0f, 0), v(1.8f, .2f, .02f), .13f, .1f), cone(l, v(1.8f, .2f, .02f), v(2.9f, .12f, -.1f), .1f, .07f));
  tongue = fminf(tongue, fminf(cone(l, v(2.9f, .12f, -.1f), v(3.6f, .4f, -.42f), .07f, .015f), cone(l, v(2.9f, .12f, -.1f), v(3.65f, .3f, .2f), .07f, .015f)));
  if (tongue < best) best = tongue, kind = TONGUE;
  if (what) *what = kind;
  return best;
}

static float snake_field(V p, int *nearest, float *part) {
  float best = 1e9f;
  for (int c = 0; c < POINTS / CHUNK; c++) {
    if (len(sub(p, chunk[c].at)) - chunk[c].r > best) continue;
    for (int i = c * CHUNK; i < (c + 1) * CHUNK && i < POINTS - 1; i++) {
      V a = snake[i].at, ab = sub(snake[i + 1].at, a);
      float h = clamp(dot(sub(p, a), ab) / dot(ab, ab), 0, 1), d = len(sub(sub(p, a), mul(ab, h))) - lerp(snake[i].r, snake[i + 1].r, h);
      if (d < best) {
        best = d;
        if (nearest) *nearest = i, *part = h;
      }
    }
  }
  return best;
}

static float tower_field(const Tower *t, V p, int *what) {
  V q = sub(p, t->at);
  float r = sqrtf(q.x * q.x + q.z * q.z), high = t->top, R = t->radius;
  float reach = fmaxf(r - R * 1.5f, q.y - high - t->roof - R);
  if (reach > R) return reach;
  float turn = atan2f(q.z, q.x) + t->turn;
  float d = fmaxf(r - R, q.y - high);
  /* the part that hangs over, on little arches */
  float over = fmaxf(r - lerp(R, R * 1.22f, step2(high - R * .75f, high - R * .45f, q.y)), fmaxf(high - R * .75f - q.y, q.y - high));
  float arch = 3.14159f / 9, a = (fract(turn / arch / 2) - .5f) * 2 * arch * R * 1.2f;
  over = smax(over, -fmaxf(fabsf(a) - R * .13f, q.y - high + R * .42f + a * a * 2 / R), R * .03f);
  d = fminf(d, over);
  if (t->crown) {
    float merlon = fmaxf(fabsf(r - R * 1.12f) - R * .1f, fmaxf(fabsf(a) - R * .22f, fabsf(q.y - high - R * .12f) - R * .3f));
    d = fminf(d, merlon);
  }
  int kind = STONE;
  /* a pointed window, sunk into the wall */
  float around = 3.14159f * 2 / 3, w = (fract(turn / around) - .5f) * around * R, storey = R * 2.1f, h = q.y - high + R * 1.9f;
  h -= storey * clamp(roundf(h / storey), -6, 0);
  float opening = fmaxf(fabsf(w) - R * .17f + fmaxf(h, 0) * .42f, fabsf(h) - R * .42f);
  d = smax(d, -fmaxf(opening, R * .86f - r), R * .03f);
  float pane = fmaxf(opening, r - R * .9f);
  if (pane < d) d = pane, kind = WINDOW;
  if (t->roof > 0) {
    float c = R * (t->crown ? .98f : 1.42f), y = q.y - high - (t->crown ? R * .1f : 0);
    float bend = r - c * powf(clamp(1 - y / t->roof, 0, 1), 1.18f);
    float roof = fmaxf(bend * t->roof / sqrtf(t->roof * t->roof + c * c * 1.4f), -y);
    roof = fminf(roof, cone(q, v(0, high + t->roof - R * .3f, 0), v(0, high + t->roof + R * .55f, 0), R * .05f, R * .02f));
    if (roof < d) d = roof, kind = ROOF;
  }
  if (what) *what = kind;
  return d * .8f;
}

static float box_field(const Box *b, V p) {
  V q = sub(p, b->at);
  float c = cosf(b->turn), s = sinf(b->turn);
  q = v(fabsf(q.x * c + q.z * s) - b->size.x, fabsf(q.y) - b->size.y, fabsf(-q.x * s + q.z * c) - b->size.z);
  return len(v(fmaxf(q.x, 0), fmaxf(q.y, 0), fmaxf(q.z, 0))) + fminf(fmaxf(q.x, fmaxf(q.y, q.z)), 0) - .03f;
}

static float hill(V p) { /* what the castle stands on */
  if (is_maze) {
    float far = len(v(p.x * .62f - 1.2f, 0, p.z + 44)), top = 9.5f * expf(-far * far / 95) - 1.2f + 3.2f * (fbm(v(p.x * .35f, 0, p.z * .35f), 3) - .4f) * step2(-16, -24, p.z);
    return p.z > -15 ? 1e9f : (p.y - top) * .55f;
  }
  float far = len(v(p.x * .5f + 1.f, 0, p.z + 13)), top = -8 + 5.6f * expf(-far * far / 22) + 2.6f * (fbm(v(p.x * .5f, 0, p.z * .5f), 4) - .4f);
  return p.z > -3 ? 1e9f : (p.y - top) * .5f;
}

static float apple_field(V p, int *what) { /* 1 is its radius */
  float r = sqrtf(p.x * p.x + p.z * p.z), around = atan2f(p.z, p.x);
  float lobes = 1 + .035f * cosf(around * 5) * step2(.1f, -.9f, p.y);
  V q = v(r / lobes - .36f - .06f * p.y, p.y * .96f, 0);
  float best = sqrtf(q.x * q.x + q.y * q.y) - .66f;
  int kind = APPLE;
  float stalk = fminf(cone(p, v(0, .3f, 0), v(.05f, .85f, 0), .05f, .05f), cone(p, v(.05f, .85f, 0), v(.2f, 1.15f, .02f), .05f, .075f));
  if (stalk < best) best = stalk, kind = STALK;
  V l = sub(p, v(.52f, 1.f, .1f));
  l = v(l.x * .9f + l.y * .43f, -l.x * .43f + l.y * .9f + l.x * l.x * .35f, l.z);
  float leaf = fmaxf(ellipsoid(l, v(.5f, .3f, .24f)), fabsf(l.y + fabsf(l.z) * .3f) - .02f) * .7f;
  if (leaf < best) best = leaf, kind = LEAF;
  if (what) *what = kind;
  return best;
}

static float field(V p, int *what) {
  float best = 1e9f, d;
  int kind = NOTHING, k = 0;
#define TRY(value, name) if ((d = (value)) < best) best = d, kind = (name)
  TRY(snake_field(p, NULL, NULL), SKIN);
  V q = sub(p, head);
  if (len(q) - 4.2f * head_size < best) {
    q = mul(v(dot(q, forward), dot(q, up), dot(q, right)), 1 / head_size);
    d = head_field(q, what ? &k : NULL) * head_size * .85f;
    if (d < best) best = d, kind = k;
  }
  for (int i = 0; i < apple_count; i++)
    if (len(sub(p, apples[i])) - 1.5f * apple_size[i] < best) {
      d = apple_field(mul(sub(p, apples[i]), 1 / apple_size[i]), what ? &k : NULL) * apple_size[i] * .8f;
      if (d < best) best = d, kind = k;
    }
  for (int i = 0; i < tower_count; i++) {
    d = tower_field(&towers[i], p, what ? &k : NULL);
    if (d < best) best = d, kind = k;
  }
  for (int i = 0; i < box_count; i++) TRY(box_field(&boxes[i], p), STONE);
  TRY(hill(p), ROCK);
  TRY(p.y - floor_level, FLOOR);
  if (what) *what = kind;
  return best;
}

/* --- Surfaces ---------------------------------------------------------------------------------------------- */

/* Bricks: how high the surface is, and which brick. */
static float bricks(float x, float y, float w, float h, float *which) {
  float row = floorf(y / h), column = x / w + fract(row * .5f) + hash((int)row, 7, 1) * .2f;
  float a = fract(column) - .5f, b = fract(y / h) - .5f;
  *which = hash((int)floorf(column), (int)row, 3);
  float edge = fminf((.5f - fabsf(a)) * w, (.5f - fabsf(b)) * h);
  return step2(0, h * .16f, edge);
}

static float relief(V p, int kind, V *colour, float *shine) {
  float which = 0, high = 0, rough = fbm(mul(p, 5), 4);
  *shine = .05f;
  switch (kind) {
    case STONE: {
      const Tower *near = NULL;
      float best = 1e9f, x, y = p.y, size = .34f;
      for (int i = 0; i < tower_count; i++) {
        V q = sub(p, towers[i].at);
        float d = fabsf(sqrtf(q.x * q.x + q.z * q.z) - towers[i].radius * 1.1f) / towers[i].radius;
        if (d < best && d < .4f) best = d, near = &towers[i];
      }
      if (near) {
        x = atan2f(p.z - near->at.z, p.x - near->at.x) * near->radius;
        size = near->radius * .3f;
        float bricks_around = roundf(6.28318f * near->radius / (size * 1.9f));
        high = bricks(x, y, 6.28318f * near->radius / bricks_around, size, &which);
      } else {
        const Box *b = &boxes[0];
        for (int i = 0; i < box_count; i++) if (box_field(&boxes[i], p) < box_field(b, p)) b = &boxes[i];
        V q = sub(p, b->at);
        float c = cosf(b->turn), s = sinf(b->turn);
        q = v(q.x * c + q.z * s, q.y, -q.x * s + q.z * c);
        float dx = fabsf(q.x) - b->size.x, dy = fabsf(q.y) - b->size.y, dz = fabsf(q.z) - b->size.z;
        x = dx > dz ? q.z : q.x, y = q.y + b->size.y, size = is_maze ? .3f : .36f;
        if (dy > dx && dy > dz) y = q.z + b->size.z, x = q.x, size = b->size.z * (is_maze ? 2 : .8f);
        high = bricks(x + 40, y, size * 2, size, &which);
      }
      V stone = mix(rgb(is_maze ? 0x7d8494 : 0x6d6a92), rgb(is_maze ? 0xc2bfae : 0xa79dbf), which);
      stone = mix(stone, rgb(is_maze ? 0x5f8a52 : 0x55608a), step2(.52f, .7f, fbm(mul(p, 1.7f), 3)) * .7f);
      *colour = mul(mix(rgb(0x1a1830), stone, .25f + .75f * high), .7f + .6f * rough);
      return high * .05f + rough * .035f;
    }
    case ROOF: {
      float y = p.y * 3.2f, row = floorf(y), x = atan2f(p.z, p.x) * 11;
      for (int i = 0; i < tower_count; i++) {
        V q = sub(p, towers[i].at);
        if (sqrtf(q.x * q.x + q.z * q.z) < towers[i].radius * 1.5f) x = (atan2f(q.z, q.x) + 3.2f) * 5.5f, y = p.y * 3.4f / towers[i].radius, row = floorf(y);
      }
      x += fract(row / 2);
      which = hash((int)floorf(x), (int)row, 5);
      high = 1 - fract(y);
      *colour = mul(mix(rgb(is_maze ? 0x24405e : 0x3b3f9a), rgb(is_maze ? 0x41688a : 0x6c5fc4), which), .45f + .7f * high);
      *shine = .25f;
      return high * .07f + step2(.0f, .12f, .5f - fabsf(fract(x) - .5f)) * .02f;
    }
    case WINDOW: *colour = rgb(0xffb340); return 0;
    case ROCK: *colour = mix(rgb(is_maze ? 0x16242f : 0x2a2350), rgb(is_maze ? 0x33505a : 0x584a86), rough); return rough * .5f;
    case FLOOR: {
      high = bricks(p.x + 50, p.z + 50, 1.1f, .9f, &which);
      *colour = mul(mix(rgb(0x27304a), rgb(0x46557a), which * .7f + rough * .3f), .35f + .65f * high);
      *shine = .15f;
      if (p.z < -15.2f || fabsf(p.x) > 6.3f) {
        *colour = mix(rgb(0x0a1c12), rgb(0x2c5a30), rough);
        return rough * .12f;
      }
      return high * .04f + rough * .03f;
    }
    case APPLE: *colour = mix(rgb(0xd8101c), rgb(0xff5a26), step2(.45f, .75f, rough)); *shine = 1; return 0;
    case STALK: *colour = rgb(0x5a3a1c); return rough * .02f;
    case LEAF: *colour = mix(rgb(0x2f9a2c), rgb(0x86d63a), rough); *shine = .4f; return 0;
    case MOUTH: *colour = mix(rgb(0x7c0f2c), rgb(0xe2586a), step2(.3f, .7f, rough)); *shine = .7f; return sinf(p.x * 30) * .004f;
    case FANG: *colour = rgb(0xfff4d2); *shine = .9f; return 0;
    case TONGUE: *colour = rgb(0xe01238); *shine = .8f; return 0;
    default: return 0;
  }
}

static float skin(V p, V *colour, float *shine) {
  int i = 0;
  float h = 0, s, angle, r, plate;
  V q = sub(p, head);
  V dark = rgb(0x0b5a24), green = rgb(0x2fae32), light = rgb(0x9be23c), gold = rgb(0xffc62e), belly = rgb(0xf0e08a);
  *shine = .75f;
  V mark_colour = gold;
  if (is_cg) green = rgb(0x6cc41e), light = rgb(0xc4ee3c), gold = rgb(0x118a26), dark = rgb(0x06501a), belly = rgb(0xe8eca0), mark_colour = rgb(0x0d7a22);
  V in = mul(v(dot(q, forward), dot(q, up), dot(q, right)), 1 / head_size);
  float d = snake_field(p, &i, &h);
  int on_head = in.x > -.4f && len(in) < 4 && d > .02f * head_size;
  if (is_disc && on_head) on_head = head_field(in, NULL) * head_size < d; /* the rest of the snake is close by */
  if (on_head) {
    V u = tip(in, tilt);
    float a = u.x * 3.6f + fabsf(u.z) * 3.9f, b = u.x * 3.6f - fabsf(u.z) * 3.9f - u.y * 2;
    float cell = fminf(.5f - fabsf(fract(a) - .5f), .5f - fabsf(fract(b) - .5f)), high = step2(0, .2f, cell);
    float under = step2(-.05f, -.45f, in.y) * step2(1.3f, .6f, fabsf(in.z) + .35f);
    V back = mix(green, light, step2(.1f, .9f, u.y) * .6f + .3f * hash((int)floorf(a), (int)floorf(b), 9));
    float stripe = step2(.2f, .08f, fabsf(u.y - .4f + (u.x - 1.f) * .16f)) * step2(1.2f, .6f, u.x) * step2(.45f, .75f, fabsf(u.z));
    back = mix(back, dark, stripe * .9f);
    float mark = step2(.34f, .26f, fabsf(fabsf(u.z) - .34f * (1.1f - u.x * .5f)) * 1.8f + fabsf(u.x - .2f) * .24f) * step2(.3f, .5f, u.y);
    back = mix(back, mark_colour, mark);
    float lip = step2(.16f, .06f, fabsf(u.y + .03f)) * step2(.3f, .8f, u.x);
    back = mix(back, light, lip);
    V low = tip(in, -jaw);
    if (low.y < 0 && u.y < -.12f) back = mix(belly, mul(green, 1.1f), step2(-.42f, -.12f, low.y)), under = 0;
    *colour = mul(mix(back, belly, under), .45f + .6f * high);
    return high * .035f * head_size;
  }
  V c = mix(snake[i].at, snake[i + 1].at, h), out = sub(p, c);
  s = lerp(snake[i].s, snake[i + 1].s, h), r = snake[i].r;
  angle = atan2f(dot(out, snake[i].side), dot(out, snake[i].back));
  float size = .42f, a = s / size * 3.3f, b = angle * 13 / 6.28318f;
  float x = fract((a + b) * 1.f), y = fract((a - b) * 1.f), cell = fminf(.5f - fabsf(x - .5f), .5f - fabsf(y - .5f));
  float high = step2(0, .22f, cell), tone = hash((int)floorf(a + b), (int)floorf(a - b), 2);
  float side = fabsf(angle);
  V body = mix(green, mix(dark, light, tone), .35f);
  body = mix(body, light, step2(1.f, 1.9f, side) * .45f);
  float diamond = side / 1.02f + fabsf(fract(s / 1.25f) - .5f) * 2;
  body = mix(body, dark, step2(1.2f, 1.08f, diamond) * .95f);
  body = mix(body, gold, step2(.86f, .74f, diamond));
  body = mix(body, dark, step2(.42f, .3f, diamond) * .85f);
  plate = step2(0, .16f, .5f - fabsf(fract(s / .2f) - .5f));
  float under = step2(1.95f, 2.15f, side);
  *colour = mul(mix(body, belly, under), .4f + .65f * lerp(high, plate, under));
  return lerp(high * .035f, plate * .02f, under) * r / .42f;
}

/* --- Light ------------------------------------------------------------------------------------------------- */

static V surface_normal(V p, float e) {
  V k[4] = {v(1, -1, -1), v(-1, -1, 1), v(-1, 1, -1), v(1, 1, 1)}, n = v(0, 0, 0);
  for (int i = 0; i < 4; i++) n = add(n, mul(k[i], field(add(p, mul(k[i], e)), NULL)));
  return norm(n);
}
static float shadow(V p, V to, float softness, float far) {
  float light = 1, t = .06f;
  for (int i = 0; i < 90 && t < far; i++) {
    float d = field(add(p, mul(to, t)), NULL);
    light = fminf(light, softness * d / t);
    if (light < .005f) return 0;
    t += clamp(d * .6f, .03f, .5f);
  }
  return light * light * (3 - 2 * light);
}
static float openness(V p, V n) {
  float sum = 0, weight = 1;
  for (int i = 1; i <= 5; i++, weight *= .7f) {
    float h = .09f * i * i * .5f;
    sum += (h - field(add(p, mul(n, h)), NULL)) * weight;
  }
  return clamp(1 - 1.5f * sum, 0, 1);
}

/* A bat around 0, with a wingspan of 2. */
static int bat(float x, float y) {
  x = fabsf(x);
  if (x > 1) return 0;
  float top = .16f + .34f * sinf(x * 3.0f) * (1 - x * .35f), bottom = -.2f + .42f * x + .17f * fabsf(sinf(x * 9.4f));
  if (x < .13f) top = .2f + .22f * step2(.02f, .1f, x) * step2(.13f, .1f, x), bottom = -.3f;
  return y < top && y > bottom;
}

/* The sky, by the place in the picture: x is 0 in the middle, y runs from 0 at the bottom to 1. */
static V sky(float x, float y, float *glow) {
  V top = is_maze ? rgb(0x050a1e) : rgb(0x0a0838), middle = is_maze ? rgb(0x14407c) : rgb(0x4a2a94), low = is_maze ? rgb(0x3f94a4) : rgb(0xe0628a);
  float horizon = is_maze ? .5f : .18f, h = clamp((y - horizon) / (1 - horizon), 0, 1);
  V c = h < .45f ? mix(low, middle, step2(0, .45f, h)) : mix(middle, top, step2(.45f, 1, h));
  float dx = x - moon_x, dy = y - moon_y, far = sqrtf(dx * dx + dy * dy);
  float sx = floorf(x * 90), sy = floorf(y * 90), seed = hash((int)sx, (int)sy, 11);
  if (seed > .93f) {
    float a = x * 90 - sx - .2f - .6f * hash((int)sx, (int)sy, 12), b = y * 90 - sy - .2f - .6f * hash((int)sx, (int)sy, 13), size = (seed - .93f) * 3;
    c = add(c, mul(v(.9f, .95f, 1), 1.6f * step2(size, 0, sqrtf(a * a + b * b)) * step2(.25f, .7f, h)));
  }
  V shine = is_maze ? v(.75f, .95f, 1.f) : v(1.f, .86f, .55f);
  c = add(c, mul(shine, .5f * expf(-powf(fmaxf(far - moon_r, 0) / .13f, .8f) * 1.3f)));
  if (far < moon_r) {
    float nx = dx / moon_r, ny = dy / moon_r, crater = fbm(v(nx * 2.6f + 3, ny * 2.6f, 1.5f), 5);
    V moon = mix(is_maze ? rgb(0xf4f6e2) : rgb(0xfff0b4), is_maze ? rgb(0x9fb6b8) : rgb(0xe8bc70), step2(.44f, .7f, crater));
    moon = mul(moon, (1.35f - .4f * (nx * nx + ny * ny)) * (.93f + .2f * nx));
    c = mix(c, moon, step2(moon_r, moon_r - .003f, far));
  }
  V q = v(x * 2.1f, y * 7.5f, is_maze ? 4.f : 1.f);
  float warp = fbm(v(q.x + 5, q.y, q.z), 4), cloud = fbm(v(q.x * 1.5f + warp * 2.2f, q.y * 1.1f + warp * 1.3f, q.z + 8), 6);
  float thick = step2(.47f, .66f, cloud + .1f * (1 - h)), above = fbm(v(q.x * 1.5f + warp * 2.2f, q.y * 1.1f + .35f + warp * 1.3f, q.z + 8), 6);
  float lit = clamp(.5f + (cloud - above) * 5, 0, 1), near = expf(-far * 3.2f);
  V shade = is_maze ? rgb(0x122a44) : rgb(0x3a1f74), bright = is_maze ? rgb(0x9fd0d8) : rgb(0xff9fb0);
  V puff = mix(shade, bright, lit * (.25f + .85f * near));
  c = mix(c, puff, thick * lerp(is_maze ? .75f : .45f, .88f, step2(moon_r * .8f, moon_r * 1.5f, far)));
  *glow = far;
  static const float all[3][4][4] = {{{.022f, .022f, .044f, .2f}, {-.09f, .045f, .026f, -.3f}, {.05f, -.055f, .02f, .1f}, {.2f, .12f, .022f, .35f}},
                                     {{.027f, .04f, .046f, .2f}, {-.085f, .062f, .026f, -.3f}, {-.05f, -.05f, .02f, .1f}, {.2f, .12f, .022f, .35f}},
                                     {{-.02f, .02f, .05f, .2f}, {.075f, .11f, .028f, -.3f}, {-.17f, -.09f, .026f, .1f}, {-.14f, .14f, .02f, .35f}}};
  const float (*bats)[4] = all[is_maze ? 2 : is_wide];
  for (int i = 0; i < 4; i++) {
    float bx = (x - moon_x - bats[i][0]) / bats[i][2], by = (y - moon_y - bats[i][1]) / bats[i][2], a = bats[i][3];
    if (bat(bx * cosf(a) + by * sinf(a), -bx * sinf(a) + by * cosf(a))) c = is_maze ? rgb(0x07101c) : rgb(0x140b30);
  }
  return c;
}

typedef struct { V colour; float depth; int kind; V normal; } Sample;

/* --- The light of the Xbox --------------------------------------------------------------------------------- */

static V look_x, look_y, look_z; /* where the camera looks */
static struct { V at, colour; float reach; } lamps[4];
static int lamp_count;

static V cg_sky(float x, float y) {
  float h = clamp(y, 0, 1);
  V c = h < .5f ? mix(rgb(0x1d5a4e), rgb(0x0d2b4e), step2(.12f, .5f, h)) : mix(rgb(0x0d2b4e), rgb(0x02040c), step2(.5f, 1, h));
  float dx = x - moon_x, dy = y - moon_y, far = sqrtf(dx * dx + dy * dy);
  float sx = floorf(x * 110), sy = floorf(y * 110), seed = hash((int)sx, (int)sy, 11);
  if (seed > .9f) {
    float a = x * 110 - sx - .2f - .6f * hash((int)sx, (int)sy, 12), b = y * 110 - sy - .2f - .6f * hash((int)sx, (int)sy, 13), size = (seed - .9f) * 2.4f;
    c = add(c, mul(v(.8f, .95f, 1), 1.7f * step2(size, 0, sqrtf(a * a + b * b)) * step2(.35f, .75f, h)));
  }
  c = add(c, mul(v(.45f, .85f, .95f), .55f * expf(-powf(fmaxf(far - moon_r, 0) / .10f, .75f) * 1.25f)));
  if (far < moon_r) {
    float nx = dx / moon_r, ny = dy / moon_r, round = sqrtf(fmaxf(1 - nx * nx - ny * ny, 0));
    V on = v(nx * 1.5f + 3, ny * 1.5f + 1, round * 1.5f);
    float seas = step2(.42f, .58f, fbm(on, 5)), pits = fbm(mul(on, 5), 4);
    V moon = mul(mix(rgb(0xe9f2e6), rgb(0x6d868e), seas * .9f), (.86f + .62f * pits) * (.45f + .6f * powf(round, .6f)));
    c = mix(c, moon, step2(moon_r, moon_r - .003f, far));
  }
  V q = v(x * 1.7f + 2, y * 6.5f, 9.f);
  float warp = fbm(v(q.x + 5, q.y, q.z), 4), cloud = fbm(v(q.x * 1.4f + warp * 2.4f, q.y + warp * 1.3f, q.z + 8), 6);
  float above = fbm(v(q.x * 1.4f + warp * 2.4f, q.y + .3f + warp * 1.3f, q.z + 8), 6), thick = step2(.5f, .72f, cloud + .12f * (1 - h));
  V puff = mix(rgb(0x0a1a2a), rgb(0x9fd8d0), clamp(.35f + (cloud - above) * 5, 0, 1) * (.12f + .9f * expf(-fmaxf(far - moon_r * .6f, 0) * 5)));
  return mix(c, puff, thick * lerp(.2f, .8f, step2(moon_r * .75f, moon_r * 1.3f, far)));
}

/* The same sky, for a ray that goes anywhere */
static V cg_sky_of(V to) {
  float z = fmaxf(dot(to, look_z), .15f);
  return cg_sky(dot(to, look_x) / z * zoom / 2, clamp(.5f + fabsf(dot(to, look_y)) / z * zoom / 2, 0, 1));
}

static Sample cg_trace(V from, V to, float sx, float sy, int bounces) {
  Sample out = {.depth = 1e9f};
  float t = bounces ? .05f : .5f;
  int kind = NOTHING, hit = 0;
  for (int i = 0; i < (bounces ? 90 : 280) && t < 70; i++) {
    float d = field(add(from, mul(to, t)), NULL);
    if (d < .0006f * (t + bounces * 4)) { hit = 1; break; }
    t += d * .92f;
  }
  if (!hit) {
    out.colour = bounces ? cg_sky_of(to) : cg_sky(sx, sy);
    return out;
  }
  V p = add(from, mul(to, t)), n = surface_normal(p, .0008f * (t + bounces * 6)), c = v(0, 0, 0), smooth = n, own = v(0, 0, 0), none;
  field(p, &kind);
  float shine = 0, e = .0022f * (t + bounces * 6), s0, mirror = 0, open_floor = 1;
  if (kind == EYE) {
    V q = mul(sub(p, head), 1 / head_size), u = tip(v(dot(q, forward), dot(q, up), dot(q, right)), tilt), o = norm(sub(v(u.x, u.y, fabsf(u.z)), v(1.02f, .43f, .7f)));
    V gaze = norm(v(.55f, .05f, .85f)), across = norm(cross(v(0, 1, 0), gaze));
    float a = dot(o, across), b = o.y - gaze.y, ring = sqrtf(a * a + b * b), rays = noise(v(atan2f(b, a) * 9, ring * 3, 1));
    c = mix(rgb(0xff3a00), rgb(0xffd23a), step2(.7f, .1f, ring));
    own = mul(c, 1.5f * (.6f + .7f * rays));
    if (fabsf(a) < .15f * (1 - b * b * 2.2f)) c = own = v(0, 0, 0);
    if (ring > .8f) c = rgb(0x0c1a08), own = v(0, 0, 0);
    shine = 2.2f, mirror = .12f;
  } else {
    float high = kind == SKIN ? skin(p, &c, &shine) : relief(p, kind, &c, &shine);
    V g = v(0, 0, 0), axis[3] = {v(1, 0, 0), v(0, 1, 0), v(0, 0, 1)};
    for (int i = 0; i < 3; i++) {
      V q = add(p, mul(axis[i], e));
      float a = kind == SKIN ? skin(q, &none, &s0) : relief(q, kind, &none, &s0);
      g = add(g, mul(axis[i], (a - high) / e));
    }
    g = sub(g, mul(n, dot(g, n)));
    float steep = len(g), most = kind == FLOOR ? .5f : 1.3f;
    if (steep > most) g = mul(g, most / steep);
    n = norm(sub(n, g));
    float grey = dot(c, v(.3f, .59f, .11f));
    if (kind == STONE || kind == ROCK || kind == FLOOR || kind == ROOF) {
      /* there was rain, and it stands in the hollows between the stones */
      float wet = kind == FLOOR ? step2(.42f, .56f, fbm(v(p.x * .45f + 7, 3, p.z * .45f), 4)) : .15f * step2(.3f, .9f, n.y);
      c = had(mix(v(grey, grey, grey), c, .25f), kind == ROOF ? v(.55f, .8f, 1.f) : v(.80f, .95f, 1.10f));
      c = mul(c, 1 - .55f * wet);
      n = norm(mix(n, smooth, wet * .88f));
      shine = lerp(.25f, 1.3f, wet), mirror = lerp(.03f, .30f, wet), open_floor = lerp(1, .8f, wet);
    } else if (kind == SKIN) {
      /* deeper colours than on paper of 1990 */
      c = v(powf(c.x, 1.18f) * .92f, powf(c.y, 1.06f) * 1.05f, powf(c.z, 1.2f) * .8f), shine = 1.15f, mirror = .05f;
    } else if (kind == APPLE) c = had(c, v(1, .55f, .5f)), shine = 2.4f, mirror = .10f, own = v(.10f, .004f, .002f);
    else if (kind == FANG) shine = 1.8f, mirror = .05f;
    else if (kind == MOUTH || kind == TONGUE) shine = 1.8f, c = mul(c, .8f);
  }
  if (kind == WINDOW) {
    out.colour = mul(rgb(0xffa030), 2.2f), out.depth = t, out.kind = kind, out.normal = n;
  } else {
    V start = add(p, mul(smooth, .012f * (1 + t * .1f)));
    float open = bounces ? .8f : openness(p, smooth), facing = fmaxf(-dot(n, to), 0);
    float key = fmaxf(dot(n, key_light), 0), moon = fmaxf(dot(n, moon_light), 0);
    float lit = key > 0 ? key * (bounces ? .7f : shadow(start, key_light, 7, 14)) : 0, back = moon > 0 ? moon * (bounces ? .7f : shadow(start, moon_light, 14, 14)) : 0;
    V light = add(add(mul(v(1.75f, 1.85f, 1.75f), lit), mul(v(1.3f, 2.3f, 2.7f), back)), mul(mix(v(.03f, .085f, .05f), v(.07f, .13f, .20f), n.y * .5f + .5f), open * 1.2f));
    float gloss = 0;
    V directions[2] = {key_light, moon_light};
    float strong[2] = {lit > 0 ? 1.8f * fminf(lit * 4, 1) : 0, back > 0 ? 2.2f * fminf(back * 4, 1) : 0};
    for (int i = 0; i < 2; i++) {
      float close = fmaxf(dot(n, norm(sub(directions[i], to))), 0);
      gloss += strong[i] * (powf(close, 110) + .22f * powf(close, 18));
    }
    V sheen = mul(v(.85f, 1, 1), gloss * shine * .75f);
    for (int i = 0; i < lamp_count; i++) {
      V way = sub(lamps[i].at, p);
      float far = len(way), falls = powf(clamp(1 - far / lamps[i].reach, 0, 1), 2);
      if (falls <= 0) continue;
      way = mul(way, 1 / far);
      light = add(light, mul(lamps[i].colour, fmaxf(dot(n, way), 0) * falls * (.35f + .65f * open)));
      sheen = add(sheen, mul(lamps[i].colour, .35f * shine * falls * powf(fmaxf(dot(n, norm(sub(way, to))), 0), 40)));
    }
    float edge = powf(1 - facing, 4), rim = powf(1 - facing, 3) * step2(-.3f, .7f, dot(n, moon_light)) * (.3f + .7f * open);
    V result = add(add(had(c, light), sheen), own);
    result = add(result, mul(v(.55f, 1.1f, 1.15f), rim * (kind == SKIN || kind == APPLE || kind == FANG ? .95f : .10f)));
    if (mirror > 0 && bounces < 1) {
      V away = norm(sub(to, mul(n, 2 * dot(to, n))));
      if (dot(away, smooth) < .02f) away = norm(add(away, mul(smooth, .1f)));
      V seen = kind == SKIN ? cg_sky_of(away) : cg_trace(start, away, 0, 0, bounces + 1).colour;
      result = add(mul(result, open_floor), mul(seen, (mirror + (1 - mirror) * edge * (kind == SKIN ? .25f : .7f)) * (.4f + .6f * open)));
    }
    out.colour = result, out.depth = t, out.kind = kind, out.normal = n;
  }
  if (!is_disc) out.colour = mix(out.colour, rgb(0x17463f), step2(12, 46, t) * .72f);
  return out;
}

static Sample trace(V from, V to, float sx, float sy) {
  Sample out = {.depth = 1e9f};
  float glow, t = .5f;
  int kind = NOTHING, hit = 0;
  const float far = is_maze ? 75 : 40;
  for (int i = 0; i < 260 && t < far; i++) {
    float d = field(add(from, mul(to, t)), NULL);
    if (d < .0006f * t) { hit = 1; break; }
    t += d * .92f;
  }
  if (!hit) {
    out.colour = sky(sx, sy, &glow);
    return out;
  }
  V p = add(from, mul(to, t)), n = surface_normal(p, .0008f * t), c = v(0, 0, 0);
  field(p, &kind);
  float shine = 0, e = .0025f * t;
  V none;
  float s0;
  if (kind == EYE) {
    V q = mul(sub(p, head), 1 / head_size);
    V u = tip(v(dot(q, forward), dot(q, up), dot(q, right)), tilt), o = norm(sub(v(u.x, u.y, fabsf(u.z)), v(1.02f, .43f, .7f)));
    V gaze = norm(v(.55f, .05f, .85f)), across = norm(cross(v(0, 1, 0), gaze));
    float a = dot(o, across), b = o.y - gaze.y, ring = sqrtf(a * a + b * b);
    c = mix(rgb(0xff5a10), rgb(0xffe84a), step2(.75f, .1f, ring));
    if (fabsf(a) < .17f * (1 - b * b * 2.2f)) c = rgb(0x080406);
    if (ring > .86f) c = rgb(0x12240c);
    shine = 1.4f;
  } else {
    /* the relief of the surface tilts the light */
    float high = kind == SKIN ? skin(p, &c, &shine) : relief(p, kind, &c, &shine);
    V g = v(0, 0, 0), axis[3] = {v(1, 0, 0), v(0, 1, 0), v(0, 0, 1)};
    for (int i = 0; i < 3; i++) {
      V q = add(p, mul(axis[i], e));
      float a = kind == SKIN ? skin(q, &none, &s0) : relief(q, kind, &none, &s0);
      g = add(g, mul(axis[i], (a - high) / e));
    }
    g = sub(g, mul(n, dot(g, n)));
    float steep = len(g);
    if (steep > 1.2f) g = mul(g, 1.2f / steep);
    n = norm(sub(n, g));
  }
  if (kind == WINDOW) {
    out.colour = mul(c, 1.6f), out.depth = t, out.kind = kind, out.normal = n;
  } else {
    V start = add(p, mul(n, .012f * (1 + t * .1f)));
    float open = openness(p, n), key = fmaxf(dot(n, key_light), 0), moon = fmaxf(dot(n, moon_light), 0), facing = fmaxf(-dot(n, to), 0);
    float lit = key > 0 ? key * shadow(start, key_light, 9, 14) : 0, back = moon > 0 ? moon * shadow(start, moon_light, 12, 14) : 0;
    V warm = is_maze ? v(2.1f, 1.75f, 1.25f) : v(2.5f, 1.95f, 1.45f), cold = is_maze ? v(1.1f, 2.f, 2.5f) : v(1.5f, 1.35f, 2.9f);
    V ambient = mix(is_maze ? v(.10f, .17f, .20f) : v(.36f, .14f, .26f), is_maze ? v(.17f, .27f, .42f) : v(.24f, .24f, .58f), n.y * .5f + .5f);
    V light = add(add(mul(warm, lit), mul(cold, back * .8f)), mul(ambient, open * 1.3f));
    V half = norm(sub(key_light, to)), other = norm(sub(moon_light, to));
    float gloss = powf(fmaxf(dot(n, half), 0), 48) * lit * 2.2f + powf(fmaxf(dot(n, other), 0), 30) * back * 1.4f;
    float rim = powf(1 - facing, 3.2f) * step2(-.35f, .6f, dot(n, moon_light)) * (.35f + .65f * open);
    V result = add(had(c, light), mul(v(1, .97f, .9f), gloss * shine));
    result = add(result, mul(is_maze ? v(.5f, .95f, 1.05f) : v(.85f, .7f, 1.25f), rim * (kind == SKIN || kind == APPLE ? 1.1f : kind == FLOOR || kind == ROCK ? .06f : .5f)));
    out.colour = result, out.depth = t, out.kind = kind, out.normal = n;
  }
  float haze = is_maze ? step2(18, 66, t) * .42f : step2(9, 26, t) * .5f;
  out.colour = mix(out.colour, is_maze ? rgb(0x2f5f76) : rgb(0x5b3a9c), haze);
  return out;
}

/* --- Building the scenes ----------------------------------------------------------------------------------- */

static V curve(const V *k, int n, float t) {
  int i = (int)clamp(floorf(t), 0, n - 2);
  float f = t - i;
  V a = k[i > 0 ? i - 1 : 0], b = k[i], c = k[i + 1], d = k[i + 2 < n ? i + 2 : n - 1];
  V m = mul(b, 2), l = mul(sub(c, a), f), q = mul(add(sub(mul(a, 2), mul(b, 5)), sub(mul(c, 4), d)), f * f);
  V u = mul(add(sub(mul(b, 3), a), sub(d, mul(c, 3))), f * f * f);
  return mul(add(add(m, l), add(q, u)), .5f);
}

/* The snake along these points, from the tail to the neck. What its back is turned away from is given for each. */
static void lay_snake(const V *k, const V *back, int n, float r, float neck) {
  enum { FINE = 6000 };
  static V fine[FINE], wards[FINE];
  static float reach[FINE];
  for (int i = 0; i < FINE; i++) {
    float t = (float)i / (FINE - 1) * (n - 1);
    fine[i] = curve(k, n, t), wards[i] = curve(back, n, t);
    reach[i] = i ? reach[i - 1] + len(sub(fine[i], fine[i - 1])) : 0;
  }
  float all = reach[FINE - 1];
  for (int i = 0, j = 0; i < POINTS; i++) {
    float s = all * i / (POINTS - 1), to_neck = all - s;
    while (j < FINE - 2 && reach[j + 1] < s) j++;
    snake[i].at = fine[j], snake[i].back = wards[j];
    snake[i].s = s;
    snake[i].r = r * powf(clamp(s / (all * taper), .02f, 1), .7f) * lerp(neck, 1, step2(0, r * 6, to_neck));
  }
  for (int i = 0; i < POINTS; i++) {
    V along = norm(sub(snake[i < POINTS - 1 ? i + 1 : i].at, snake[i ? i - 1 : 0].at));
    snake[i].along = along;
    snake[i].back = norm(sub(snake[i].back, mul(along, dot(along, snake[i].back))));
    snake[i].side = cross(along, snake[i].back);
  }
  for (int c = 0; c < POINTS / CHUNK; c++) {
    V a = snake[c * CHUNK].at, b = snake[c * CHUNK + CHUNK < POINTS ? c * CHUNK + CHUNK : POINTS - 1].at;
    chunk[c].at = mul(add(a, b), .5f), chunk[c].r = 0;
    for (int i = c * CHUNK; i <= (c + 1) * CHUNK && i < POINTS; i++) chunk[c].r = fmaxf(chunk[c].r, len(sub(snake[i].at, chunk[c].at)) + snake[i].r);
  }
}
static void place_head(V to, V top, float size) {
  head = snake[POINTS - 1].at, head_size = size;
  forward = norm(to), up = norm(sub(top, mul(forward, dot(top, forward)))), right = cross(forward, up);
}

static void tower_scene(int wide) {
  V k[80], b[80];
  int n = 0;
  const float r = .46f, around = 1.32f;
  for (float a = -3.4f; a <= 0.001f; a += .125f) { /* turns around the tower, from the right side */
    float angle = a * 6.28318f, away = around + r * .97f;
    k[n] = v(cosf(angle) * away, 2.05f + a * 1.72f, sinf(angle) * away), b[n++] = v(cosf(angle), .25f, sinf(angle));
  }
  const float way[][6] = {{1.95f, 2.3f, 1.1f, .8f, .8f, 0}, {1.85f, 2.35f, 2.2f, .4f, 1, .2f}, {1.35f, 1.95f, 3.25f, .2f, 1, .5f}, {.62f, 1.35f, 3.95f, 0, 1, .5f}};
  for (int i = 0; i < 4; i++) k[n] = v(way[i][0], way[i][1], way[i][2]), b[n++] = v(way[i][3], way[i][4], way[i][5]);
  lay_snake(k, b, n, r, .86f);
  place_head(v(-.74f, -.44f, .68f), v(-.1f, 1, .25f), .53f);
  jaw = .62f, tilt = .3f;
  towers[tower_count++] = (Tower){v(0, 0, 0), around, 4.0f, 4.4f, .9f, 1};
  towers[tower_count++] = (Tower){v(-4.7f, -3.6f, -7), .95f, 2.6f, 2.7f, .2f, 0};
  towers[tower_count++] = (Tower){v(-2.7f, -3.4f, -8.5f), 1.1f, 4.4f, 3.1f, 1.1f, 0};
  towers[tower_count++] = (Tower){v(4.2f, -3.f, -7.5f), 1.1f, 5.4f, 3.2f, .5f, 0};
  towers[tower_count++] = (Tower){v(-6.6f, -4.f, -8), .7f, 2.6f, 2.3f, .7f, 0};
  towers[tower_count++] = (Tower){v(6.4f, -4.f, -9), .8f, 4.f, 2.6f, .1f, 0};
  boxes[box_count++] = (Box){v(-3.7f, -2.4f, -8), v(2.6f, 2.3f, .4f), 0};
  boxes[box_count++] = (Box){v(2.6f, -2.f, -8), v(3.6f, 2.6f, .4f), 0};
  /* the parapet in front, with an apple on it */
  boxes[box_count++] = (Box){v(0, -3.55f, 4.7f), v(7, 1.5f, .55f), 0};
  for (int i = 0; i < 3; i++) boxes[box_count++] = (Box){v(1.55f + i * 2.3f, -1.75f, 4.7f), v(.62f, .45f, .55f), 0};
  apples[apple_count] = v(-1.42f, -1.41f, 4.85f), apple_size[apple_count++] = .62f;
  apples[apple_count] = v(-.05f, -1.62f, 4.75f), apple_size[apple_count++] = .4f;
  eye = v(-.9f, .3f, 13.9f), look = v(-.1f, 1.62f, 0), zoom = 2.36f;
  moon_x = -.262f, moon_y = .565f, moon_r = .125f;
  if (wide) eye = v(-.9f, .3f, 13.9f), look = v(-.05f, 2.05f, 0), zoom = 2.3f, moon_x = -.385f, moon_y = .47f, moon_r = .13f;
  key_light = norm(v(-.55f, .62f, .85f)), moon_light = norm(v(-.75f, .35f, -.62f));
}

static void add_lamp(V at, V colour, float reach) {
  lamps[lamp_count].at = at, lamps[lamp_count].colour = colour, lamps[lamp_count++].reach = reach;
}

/* The end of the climb: the snake is on the roof of the highest tower, in front of the moon. */
static void roof_scene(void) {
  is_cg = 1, floor_level = 0;
  static const float way[][6] = {{-9, -2.5f, -9, 0, 1, 0}, {-6.6f, 1.2f, -5.8f, 0, 1, 0}, {-5.4f, 2.15f, -4.6f, 0, 1, 0}, {-3.9f, .85f, -3.f, 0, 1, 0}, {-1.2f, .62f, -2.4f, 0, 1, 0},
      {2.0f, .62f, -2.3f, 0, 1, 0}, {4.1f, .62f, -.9f, 0, 1, 0}, {4.4f, .62f, 1.4f, 0, 1, 0}, {2.9f, .62f, 3.4f, 0, 1, 0}, {.4f, .62f, 4.2f, 0, 1, 0}, {-2.2f, .62f, 3.5f, 0, 1, 0},
      {-3.3f, .72f, 1.6f, 0, 1, 0}, {-2.5f, 1.05f, -.2f, .2f, 1, 0}, {-.7f, 1.6f, -.9f, .1f, 1, -.3f}, {1.1f, 2.5f, -.9f, .3f, .8f, -.6f}, {2.05f, 3.75f, -.6f, .75f, .4f, -.6f},
      {1.95f, 5.05f, -.05f, .5f, .5f, -.8f}, {1.25f, 5.95f, .8f, .2f, 1, -.4f}, {.45f, 6.15f, 1.8f, 0, 1, .1f}};
  V k[40], b[40];
  int n = 0;
  for (unsigned i = 0; i < sizeof way / sizeof *way; i++) k[n] = v(way[i][0], way[i][1], way[i][2]), b[n++] = v(way[i][3], way[i][4], way[i][5]);
  lay_snake(k, b, n, .66f, .84f);
  place_head(v(-.42f, -.36f, .84f), v(-.12f, 1, .3f), .86f);
  jaw = .60f, tilt = .30f;
  /* the wall around the roof, with its teeth */
  boxes[box_count++] = (Box){v(0, .55f, -6), v(12, .6f, .5f), 0};
  for (int i = -5; i <= 5; i++) boxes[box_count++] = (Box){v(i * 2.05f + .5f, 1.45f, -6), v(.62f, .5f, .5f), 0};
  /* the other towers are all lower */
  static const float at[][6] = {{-8.6f, -20, 1.5f, 5.0f, 4.2f, 1.45f}, {-13.2f, -25, 1.5f, 4.2f, 4.2f, 1.7f}, {9.4f, -23, 1.7f, 5.9f, 4.7f, 1.7f}, {13.6f, -27, 1.4f, 4.4f, 4.4f, 1.45f}, {5.6f, -30, 1.2f, 3.0f, 3.6f, 1.5f}, {-5.4f, -30, 1.2f, 3.4f, 3.8f, 1.6f}};
  for (unsigned i = 0; i < sizeof at / sizeof *at; i++) towers[tower_count++] = (Tower){v(at[i][0], -6, at[i][1]), at[i][2], at[i][3] + 6, at[i][4], at[i][5], 0};
  apples[apple_count] = v(-2.0f, .66f, 6.4f), apple_size[apple_count++] = .66f;
  apples[apple_count] = v(-.55f, .44f, 6.0f), apple_size[apple_count++] = .44f;
  eye = v(-.6f, 2.5f, 16.5f), look = v(.1f, 2.62f, 0), zoom = 2.42f;
  moon_x = .02f, moon_y = .745f, moon_r = .225f;
  key_light = norm(v(-.65f, .75f, .8f)), moon_light = norm(v(.25f, .55f, -.8f));
  add_lamp(v(-.6f, 4.0f, 4.6f), v(.25f, 1.1f, .15f), 6.5f);
  add_lamp(v(-1.8f, 1.3f, 7.8f), v(1.3f, .25f, .1f), 3.5f);
  add_lamp(v(2, 1.6f, 6.5f), v(.12f, .9f, .1f), 8);
}

/* From above, wound around the hole in the disc. The disc has a radius of 6. */
static void coil_scene(void) {
  is_cg = is_disc = 1, floor_level = 0;
  V k[90], b[90];
  int n = 0;
  /* once around close to the hole, and a good half round more outside of that: each angle in degrees and how far out it is */
  static const float way[][2] = {{-408, 2.12f}, {-360, 2.12f}, {-315, 2.14f}, {-270, 2.17f}, {-225, 2.19f}, {-180, 2.21f}, {-135, 2.24f}, {-90, 2.32f}, {-45, 2.56f}, {0, 2.86f}, {45, 3.10f}, {90, 3.24f}, {135, 3.36f}, {165, 3.50f}, {184, 3.66f}};
  const int last = sizeof way / sizeof *way - 1;
  const float r = .50f;
  for (int i = 0; i <= last; i++) {
    float part = (float)i / last, angle = way[i][0] * .0174533f;
    k[n] = v(cosf(angle) * way[i][1], r * (.12f + .88f * step2(0, .6f, part)) + .34f * step2(.88f, 1, part), sinf(angle) * way[i][1]), b[n++] = v(0, 1, 0);
  }
  taper = .62f;
  lay_snake(k, b, n, r, .86f);
  place_head(v(-.24f, .02f, -.97f), v(-.12f, 1, .1f), .70f);
  jaw = .34f, tilt = .2f;
  apples[apple_count] = v(3.45f, .66f, 3.0f), apple_size[apple_count++] = .66f;
  apples[apple_count] = v(-3.75f, .5f, 3.2f), apple_size[apple_count++] = .5f;
  apples[apple_count] = v(4.75f, .42f, .9f), apple_size[apple_count++] = .42f;
  eye = v(0, 30, 6), look = v(0, 0, 0), zoom = 5.0f;
  moon_x = 0, moon_y = 3, moon_r = .1f;
  key_light = norm(v(-.62f, .62f, -.45f)), moon_light = norm(v(.75f, .42f, -.5f));
  add_lamp(v(-4.2f, 2.6f, 4.4f), v(.3f, 1.1f, .15f), 6);
  add_lamp(v(3.5f, 2.6f, 3.4f), v(.12f, .8f, .1f), 7);
}

static void maze_scene(int wide) {
  is_maze = 1, floor_level = 0;
  /* walls: from x and z, to x and z */
  static const float walls[][4] = {
      {-6, 7, -6, -15}, {6, 7, 6, -15}, {-6, -15, -1.1f, -15}, {1.1f, -15, 6, -15}, {-3.6f, 5.2f, -3.6f, -.6f}, {-3.6f, -.6f, .9f, -.6f},
      {3.4f, 4.f, 3.4f, -3.4f}, {3.4f, -3.4f, -1.2f, -3.4f}, {-6, -3.4f, -3.7f, -3.4f}, {-3.6f, -6.2f, 3.6f, -6.2f}, {3.6f, -6.2f, 3.6f, -9},
      {-3.6f, -6.2f, -3.6f, -11.8f}, {-1, -9, 3.6f, -9}, {-3.6f, -11.8f, 1.6f, -11.8f}, {3.8f, -11.9f, 6, -11.9f}, {.9f, 1.9f, .9f, -.6f}};
  for (unsigned i = 0; i < sizeof walls / sizeof *walls; i++) {
    const float *w = walls[i];
    boxes[box_count++] = (Box){v((w[0] + w[2]) / 2, .5f, (w[1] + w[3]) / 2), v(fabsf(w[2] - w[0]) / 2 + .26f, .55f, fabsf(w[3] - w[1]) / 2 + .26f), 0};
  }
  static const float way[][3] = {{-1.8f, .1f, -13.6f}, {-4.6f, .2f, -13.4f}, {-4.9f, .3f, -11}, {-4.9f, .34f, -7.8f}, {-4.7f, .36f, -5.2f}, {-3, .36f, -4.75f}, {.4f, .36f, -4.85f},
      {3.6f, .36f, -4.8f}, {4.6f, .36f, -4.2f}, {4.5f, .36f, -2}, {4.25f, .36f, 1.5f}, {4.17f, .36f, 4.3f}, {3.45f, .36f, 5.25f}, {2.6f, .36f, 4.6f}, {2.15f, .36f, 3.f}, {2.f, .38f, 1.1f},
      {1.55f, .5f, .2f}, {.2f, .62f, .75f}, {-1.1f, .5f, 1.35f}, {-1.75f, .7f, 2.5f}, {-1.25f, 1.45f, 3.35f}, {-.75f, 2.15f, 3.7f}, {-.25f, 2.5f, 4.1f}};
  V k[40], b[40];
  int n = 0;
  for (unsigned i = 0; i < sizeof way / sizeof *way; i++) k[n] = v(way[i][0], way[i][1], way[i][2]), b[n++] = v(0, 1, 0);
  b[n - 4] = v(-.6f, .8f, -.5f), b[n - 3] = v(-.8f, .5f, -.6f), b[n - 2] = v(-.5f, .7f, -.7f), b[n - 1] = v(-.2f, 1, -.4f);
  lay_snake(k, b, n, .44f, .84f);
  place_head(v(.6f, -.24f, .74f), v(-.15f, 1, .1f), .58f);
  jaw = .5f, tilt = .28f;
  const float cx = 1.2f;
  static const float at[][7] = {{0, -44, 1.9f, 15.5f, 6.4f, .4f, 0}, {-4.2f, -43, 1.4f, 11.5f, 5, .9f, 0}, {4.4f, -43, 1.5f, 12.8f, 5.2f, 0, 0}, {-7.4f, -42, 1.1f, 8.2f, 4, .3f, 0},
      {7.8f, -42, 1.2f, 9.f, 4.2f, .7f, 0}, {1.9f, -40, 1.0f, 10.6f, 3.6f, .2f, 0}, {-2, -40, .95f, 9.2f, 3.4f, 1.3f, 0}};
  for (unsigned i = 0; i < sizeof at / sizeof *at; i++) towers[tower_count++] = (Tower){v(at[i][0] + cx, 0, at[i][1]), at[i][2], at[i][3], at[i][4], at[i][5], 0};
  boxes[box_count++] = (Box){v(cx, 7, -42), v(6.5f, 1.8f, .5f), 0};
  towers[tower_count++] = (Tower){v(-6, 0, -15), .8f, 2.3f, 0, 0, 1};
  towers[tower_count++] = (Tower){v(6, 0, -15), .8f, 2.3f, 0, 0, 1};
  apples[apple_count] = v(wide ? 1.9f : 2.25f, .62f, 6.f), apple_size[apple_count++] = .62f;
  apples[apple_count] = v(-4.7f, .42f, 1.5f), apple_size[apple_count++] = .42f;
  apples[apple_count] = v(1.5f, .42f, -7.6f), apple_size[apple_count++] = .42f;
  eye = v(1.1f, 5.3f, 14.2f), look = v(.75f, 3.f, 0), zoom = 2.2f;
  moon_x = -.23f, moon_y = .8f, moon_r = .15f;
  if (wide) eye = v(.9f, 3.9f, 12.4f), look = v(.3f, 2.22f, 0), zoom = 2.12f, moon_x = -.42f, moon_y = .76f, moon_r = .16f;
  key_light = norm(v(.5f, .75f, .8f)), moon_light = norm(v(-.62f, .5f, -.6f));
}

/* --- The picture ------------------------------------------------------------------------------------------- */

static int width, height, samples;
static V *picture;
static float *depth;
static int *kinds;
static float *front;
static V *normals;
static atomic_int row;

static void *work(void *unused) {
  (void)unused;
  V z = norm(sub(look, eye)), x = norm(cross(z, v(0, 1, 0))), y = cross(x, z);
  look_x = x, look_y = y, look_z = z;
  for (int j; (j = atomic_fetch_add(&row, 1)) < height;)
    for (int i = 0; i < width; i++) {
      V sum = v(0, 0, 0);
      for (int s = 0; s < samples * samples; s++) {
        float a = i + (s % samples + .5f) / samples, b = j + (s / samples + .5f) / samples;
        float sx = (a - width / 2.f) / height, sy = 1 - b / height;
        V to = norm(add(mul(z, zoom), add(mul(x, sx * 2), mul(y, sy * 2 - 1))));
        Sample hit = is_cg ? cg_trace(eye, to, sx, sy, 0) : trace(eye, to, sx, sy);
        V c = hit.colour;
        c = v(c.x / (1 + c.x * .32f), c.y / (1 + c.y * .32f), c.z / (1 + c.z * .32f));
        sum = add(sum, c);
        front[j * width + i] += (hit.kind && hit.kind != STONE && hit.kind != ROOF && hit.kind != WINDOW && hit.kind < ROCK) * 1.f / (samples * samples);
        if (!s) depth[j * width + i] = hit.depth, kinds[j * width + i] = hit.kind, normals[j * width + i] = hit.normal;
      }
      picture[j * width + i] = mul(sum, 1.f / (samples * samples));
    }
  return NULL;
}

static float line_at(int i, int j) { /* how much of an outline there is */
  float line = 0;
  const float reach = height / 900.f;
  const int at = j * width + i;
  for (int k = 0; k < 8; k++) {
    int x = i + (int)lroundf(cosf(k * .7854f) * reach), y = j + (int)lroundf(sinf(k * .7854f) * reach);
    if (x < 0 || y < 0 || x >= width || y >= height) continue;
    int o = y * width + x;
    float near = fminf(depth[at], depth[o]), gap = fabsf(depth[at] - depth[o]);
    if (near > 1e8f || near > 30) continue;
    if (gap > .05f * near) line += 1;
    else if (kinds[at] != kinds[o]) line += .7f;
  }
  return clamp(line / 4, 0, 1);
}

/* Smears the picture into patches along its edges: the calmest of eight directions wins (Kuwahara's filter). */
static V *smeared;
static void *smear(void *unused) {
  (void)unused;
  const int r = (int)fmaxf(2, height / 520.f);
  for (int j; (j = atomic_fetch_add(&row, 1)) < height;)
    for (int i = 0; i < width; i++) {
      V total = v(0, 0, 0);
      float weights = 0;
      for (int k = 0; k < 8; k++) {
        float cx = cosf(k * .7854f), cy = sinf(k * .7854f), m2 = 0, n = 0;
        V m = v(0, 0, 0);
        for (int b = -r; b <= r; b++)
          for (int a = -r; a <= r; a++) {
            if (a * a + b * b > r * r || a * cx + b * cy < -.01f || fabsf(-a * cy + b * cx) > fabsf(a * cx + b * cy) + .5f) continue;
            int x = (int)clamp(i + a, 0, width - 1), y = (int)clamp(j + b, 0, height - 1);
            V c = picture[y * width + x];
            m = add(m, c), m2 += dot(c, c), n++;
          }
        m = mul(m, 1 / n);
        float spread = fmaxf(m2 / n - dot(m, m), 0), w = 1 / powf(1e-3f + spread * 60, 4);
        total = add(total, mul(m, w)), weights += w;
      }
      smeared[j * width + i] = mul(total, 1 / weights);
    }
  return NULL;
}

/* What is very bright shines into its neighbours. */
static V *bright;
static int bright_step;
static void *spread(void *unused) {
  (void)unused;
  const int across = bright_step == 1;
  for (int j; (j = atomic_fetch_add(&row, 1)) < height;)
    for (int i = 0; i < width; i++) {
      V sum = v(0, 0, 0);
      float weights = 0;
      const float reach = height / 42.f;
      for (int k = -24; k <= 24; k++) {
        int x = across ? i + (int)(k * reach / 12) : i, y = across ? j : j + (int)(k * reach / 12);
        if (x < 0 || y < 0 || x >= width || y >= height) continue;
        float w = expf(-k * k / 40.f) + .12f * expf(-k * k / 260.f);
        sum = add(sum, mul((across ? bright : smeared)[y * width + x], w)), weights += w;
      }
      (across ? smeared : bright)[j * width + i] = mul(sum, 1 / weights);
    }
  return NULL;
}

static void together(void *(*what)(void *)) {
  pthread_t threads[8];
  row = 0;
  for (int i = 0; i < 8; i++) pthread_create(&threads[i], NULL, what, NULL);
  for (int i = 0; i < 8; i++) pthread_join(threads[i], NULL);
}

int main(int n, char **arguments) {
  if (n != 6 && n != 7) return fprintf(stderr, "paint SCENE WIDTH HEIGHT SAMPLES OUT.ppm [MASK.pgm]\n"), 1;
  int wide = is_wide = strstr(arguments[1], "-wide") != NULL;
  if (!strcmp(arguments[1], "roof")) roof_scene();
  else if (!strcmp(arguments[1], "coil")) coil_scene();
  else if (!strncmp(arguments[1], "maze", 4)) maze_scene(wide);
  else tower_scene(wide);
  width = atoi(arguments[2]), height = atoi(arguments[3]), samples = atoi(arguments[4]);
  int all = width * height;
  picture = malloc(all * sizeof *picture), smeared = malloc(all * sizeof *smeared), depth = malloc(all * sizeof *depth);
  kinds = malloc(all * sizeof *kinds), normals = malloc(all * sizeof *normals), front = calloc(all, sizeof *front);
  together(work);
  if (is_cg) {
    bright = malloc(all * sizeof *bright);
    for (int i = 0; i < all; i++) bright[i] = mul(picture[i], step2(.55f, 1.2f, fmaxf(picture[i].x, fmaxf(picture[i].y, picture[i].z))));
    bright_step = 1, together(spread);
    bright_step = 2, together(spread);
    for (int i = 0; i < all; i++) {
      V c = add(picture[i], mul(bright[i], .42f));
      float dx = (float)(i % width) / width - .5f, dy = (float)(i / width) / height - .5f, veil = is_disc ? 1 : 1 - .9f * step2(.25f, .85f, sqrtf(dx * dx + dy * dy));
      c = mul(c, 1.05f * veil);
      /* dark places get darker */
      picture[i] = smeared[i] = v(c.x * c.x / (c.x + .035f), c.y * c.y / (c.y + .035f), c.z * c.z / (c.z + .035f));
    }
  } else {
    for (int j = 0; j < height; j++)
      for (int i = 0; i < width; i++) smeared[j * width + i] = mul(picture[j * width + i], 1 - .82f * line_at(i, j));
    memcpy(picture, smeared, all * sizeof *picture);
    together(smear);
  }
  FILE *f = fopen(arguments[5], "wb");
  if (!f) return perror(arguments[5]), 1;
  fprintf(f, "P6\n%d %d\n255\n", width, height);
  for (int i = 0; i < all; i++) {
    V c = mix(smeared[i], picture[i], .25f);
    float grain = (hash(i % width, i / width, 77) - .5f) * .035f, grey = dot(c, v(.3f, .59f, .11f));
    c = add(v(grey, grey, grey), mul(sub(c, v(grey, grey, grey)), 1.12f));
    float *p = &c.x;
    for (int k = 0; k < 3; k++) fputc((int)(255 * clamp(powf(fmaxf(p[k], 0), 1 / 2.2f) * (1 + grain) + grain * .2f, 0, 1) + .5f), f);
  }
  fclose(f);
  if (n == 7) {
    f = fopen(arguments[6], "wb");
    if (!f) return perror(arguments[6]), 1;
    fprintf(f, "P5\n%d %d\n255\n", width, height);
    for (int i = 0; i < all; i++) fputc((int)(255 * clamp(front[i], 0, 1) + .5f), f);
    fclose(f);
  }
  return 0;
}
