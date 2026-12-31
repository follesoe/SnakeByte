// Draws the castle. See render.hpp.

#include "render.hpp"

#include <GL/gl.h>
#include <GL/glext.h>
#include <SDL3/SDL.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdio>
#include <cstring>
#include <numbers>

namespace render {

namespace {

using art::Material;
using art::Vertex;
using xodk::math::Cross;
using xodk::math::Dot;
using xodk::math::Normalize;
using xodk::math::Vector4;
namespace gl = xodk::graphics::gl;

constexpr float TURN = 2.0f * std::numbers::pi_v<float>;

#ifndef SMALL_SCREEN
#define SMALL_SCREEN false  // true: 640 x 480, also when the television could show more
#endif

SDL_Window *window;
SDL_GLContext context;
int width, height;
gl::FrameStatistics *statistics;

Matrix4 view, projection;

// --- Shapes in the memory of the graphics chip

struct Mesh {
    GLuint buffer = 0;
    GLsizei faces = 0;
};

GLuint faceCorners;  // two triangles for each face
constexpr int MOST_FACES = 16000;

void Fill(Mesh &mesh, const art::Shape &shape)
{
    if (mesh.buffer == 0)
        glGenBuffers(1, &mesh.buffer);
    mesh.faces = std::min<GLsizei>(static_cast<GLsizei>(shape.vertices.size() / 4), MOST_FACES);
    glBindBuffer(GL_ARRAY_BUFFER, mesh.buffer);
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(shape.vertices.size() * sizeof(Vertex)), shape.vertices.data(), GL_STATIC_DRAW);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

const void *At(size_t offset)
{
    return reinterpret_cast<const void *>(offset);
}

// Which parts of the corners a pass needs
enum Parts { PLACES, LIT, WARM };

void Bind(GLuint buffer, size_t offset, Parts parts)
{
    glBindBuffer(GL_ARRAY_BUFFER, buffer);
    glEnableClientState(GL_VERTEX_ARRAY);
    glVertexPointer(3, GL_FLOAT, sizeof(Vertex), At(offset + offsetof(Vertex, position)));
    if (parts == PLACES)
        return;
    glClientActiveTexture(GL_TEXTURE0);
    glEnableClientState(GL_TEXTURE_COORD_ARRAY);
    glTexCoordPointer(2, GL_FLOAT, sizeof(Vertex), At(offset + offsetof(Vertex, s)));
    if (parts == LIT) {
        glEnableClientState(GL_NORMAL_ARRAY);
        glNormalPointer(GL_FLOAT, sizeof(Vertex), At(offset + offsetof(Vertex, normal)));
        glClientActiveTexture(GL_TEXTURE1);
        glEnableClientState(GL_TEXTURE_COORD_ARRAY);
        glTexCoordPointer(3, GL_FLOAT, sizeof(Vertex), At(offset + offsetof(Vertex, tangent)));
        glClientActiveTexture(GL_TEXTURE0);
    } else {
        glEnableClientState(GL_COLOR_ARRAY);
        glColorPointer(4, GL_UNSIGNED_BYTE, sizeof(Vertex), At(offset + offsetof(Vertex, warm)));
    }
}

void Unbind()
{
    glClientActiveTexture(GL_TEXTURE1);
    glDisableClientState(GL_TEXTURE_COORD_ARRAY);
    glClientActiveTexture(GL_TEXTURE0);
    glDisableClientState(GL_TEXTURE_COORD_ARRAY);
    glDisableClientState(GL_COLOR_ARRAY);
    glDisableClientState(GL_NORMAL_ARRAY);
    glDisableClientState(GL_VERTEX_ARRAY);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, 0);
}

void DrawFaces(const Mesh &mesh, Parts parts)
{
    if (mesh.faces == 0)
        return;
    Bind(mesh.buffer, 0, parts);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, faceCorners);
    glDrawElements(GL_TRIANGLES, mesh.faces * 6, GL_UNSIGNED_SHORT, nullptr);
    Unbind();
}

struct Floor {
    int zone = 0, zoneAbove = 0;
    Mesh ground, walls, above, landing;
    std::vector<art::Torch> torches;
};
Floor floors[2];
Mesh headShape, appleShape, leafShape, gateShape;

// The stones of each part of the tower, once they are cut
art::Stones stones[art::ZONES];
bool cut[art::ZONES];
art::Quarry quarry;

void CutStones(int zone, int steps)
{
    if (cut[zone])
        return;
    if (quarry.Zone() != zone)
        quarry.Begin(zone);
    if (quarry.Cut(steps)) {
        stones[zone] = quarry.Take();
        cut[zone] = true;
    }
}

void Finish(int zone)
{
    while (!cut[zone])
        CutStones(zone, 64);
}

// --- The snake's body, made anew for every picture

constexpr int SIDES = 12;
constexpr int MOST_RINGS = 2600;
constexpr GLsizeiptr STREAM_BYTES = 3 * 1024 * 1024;
GLuint stream, bodyCorners;
GLintptr streamAt;
GLintptr bodyAt;
int bodyRings;

void BuildBody(const std::vector<Ring> &rings)
{
    static Vector3 around[SIDES + 1];
    if (around[0].y == 0) {
        for (int i = 0; i <= SIDES; i++) {
            float angle = TURN * static_cast<float>(i) / SIDES;
            around[i] = {std::sin(angle), std::cos(angle), 0};
        }
    }
    bodyRings = std::min(static_cast<int>(rings.size()), MOST_RINGS);
    if (bodyRings < 2) {
        bodyRings = 0;
        return;
    }
    GLsizeiptr bytes = static_cast<GLsizeiptr>(static_cast<size_t>(bodyRings) * (SIDES + 1) * sizeof(Vertex));
    GLbitfield access = GL_MAP_WRITE_BIT | GL_MAP_UNSYNCHRONIZED_BIT | GL_MAP_INVALIDATE_RANGE_BIT;
    glBindBuffer(GL_ARRAY_BUFFER, stream);
    if (streamAt + bytes > STREAM_BYTES) {
        streamAt = 0;
        access = GL_MAP_WRITE_BIT | GL_MAP_INVALIDATE_BUFFER_BIT;
    }
    auto *vertex = static_cast<Vertex *>(glMapBufferRange(GL_ARRAY_BUFFER, streamAt, bytes, access));
    if (vertex == nullptr) {
        bodyRings = 0;
        glBindBuffer(GL_ARRAY_BUFFER, 0);
        return;
    }
    for (int i = 0; i < bodyRings; i++) {
        const Ring &ring = rings[static_cast<size_t>(i)];
        Vector3 right = Normalize(Vector3{-ring.forward.z, 0, ring.forward.x});
        Vector3 up = Cross(right, ring.forward);
        for (int j = 0; j <= SIDES; j++) {
            float side = around[j].x, high = around[j].y;
            Vector3 normal = right * side + up * high;
            // it lies on the ground, so it is flatter below
            float lift = high > 0 ? high * 0.92f : high * 0.72f;
            Vector3 at = ring.at + right * (side * ring.radius * 1.06f) + up * (lift * ring.radius + ring.radius * 0.74f);
            *vertex++ = Vertex{at, normal, ring.forward, ring.along * 0.5f, 1.0f - static_cast<float>(j) / SIDES, {0, 0, 0, 255}};
        }
    }
    glUnmapBuffer(GL_ARRAY_BUFFER);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    bodyAt = streamAt;
    streamAt += (bytes + 4095) & ~GLintptr{4095};
}

void DrawBody(Parts parts)
{
    if (bodyRings == 0)
        return;
    Bind(stream, static_cast<size_t>(bodyAt), parts);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, bodyCorners);
    glDrawElements(GL_TRIANGLES, (bodyRings - 1) * SIDES * 6, GL_UNSIGNED_SHORT, nullptr);
    Unbind();
}

// --- Pictures

struct {
    Material scales, apple, leaf, iron;
    GLuint glow, flame, mist, moon, skyline, directions, map;
    art::Letters letters;
} pictures;

// Each dot holds the direction it is in, so that looking something up here makes it one unit long.
GLuint MakeDirections()
{
    constexpr int SIZE = 64;
    GLuint cube = 0;
    glGenTextures(1, &cube);
    glBindTexture(GL_TEXTURE_CUBE_MAP, cube);
    glTexParameteri(GL_TEXTURE_CUBE_MAP, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_CUBE_MAP, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_CUBE_MAP, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_CUBE_MAP, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    std::vector<uint8_t> dots(static_cast<size_t>(SIZE) * SIZE * 4, 255);
    for (int face = 0; face < 6; face++) {
        for (int y = 0; y < SIZE; y++) {
            for (int x = 0; x < SIZE; x++) {
                float s = 2.0f * (static_cast<float>(x) + 0.5f) / SIZE - 1.0f, t = 2.0f * (static_cast<float>(y) + 0.5f) / SIZE - 1.0f;
                const Vector3 sides[6] = {{1, -t, -s}, {-1, -t, s}, {s, 1, t}, {s, -1, -t}, {s, -t, 1}, {-s, -t, -1}};
                Vector3 direction = Normalize(sides[face]);
                uint8_t *dot = &dots[static_cast<size_t>(y * SIZE + x) * 4];
                dot[0] = static_cast<uint8_t>(std::lround((direction.x * 0.5f + 0.5f) * 255.0f));
                dot[1] = static_cast<uint8_t>(std::lround((direction.y * 0.5f + 0.5f) * 255.0f));
                dot[2] = static_cast<uint8_t>(std::lround((direction.z * 0.5f + 0.5f) * 255.0f));
            }
        }
        glTexImage2D(static_cast<GLenum>(GL_TEXTURE_CUBE_MAP_POSITIVE_X + face), 0, GL_RGBA8, SIZE, SIZE, 0, GL_RGBA, GL_UNSIGNED_BYTE, dots.data());
    }
    return cube;
}

void Unit(int unit, GLuint texture)
{
    glActiveTexture(static_cast<GLenum>(GL_TEXTURE0 + unit));
    if (texture != 0) {
        glBindTexture(GL_TEXTURE_2D, texture);
        glEnable(GL_TEXTURE_2D);
    } else {
        glDisable(GL_TEXTURE_2D);
    }
    glActiveTexture(GL_TEXTURE0);
}

// --- The program for each corner of what is lit

enum { SHADOW = 0, MOON = 4, EYE = 5, LANTERN = 6 };

// The vectors that the light needs go along with the surface's own directions: the moon in the first colour, the middle
// between moon and eye in the second, and the way to the lantern in the last texture's place. How strong the lantern is
// there goes into the first colour's alpha.
constexpr const char *PROGRAM = R"(!!ARBvp1.0
PARAM mvp[4] = { state.matrix.mvp };
PARAM depth = state.matrix.modelview.row[2];
PARAM shadow[4] = { program.env[0..3] };
PARAM moon = program.env[4];
PARAM eye = program.env[5];
PARAM lantern = program.env[6];
PARAM half = { 0.5, 1.0, 0.0, 0.0 };
TEMP up, to, local, s;
DP4 result.position.x, mvp[0], vertex.position;
DP4 result.position.y, mvp[1], vertex.position;
DP4 result.position.z, mvp[2], vertex.position;
DP4 result.position.w, mvp[3], vertex.position;
MOV result.texcoord[0], vertex.texcoord[0];
MOV result.texcoord[1], vertex.texcoord[0];
DP4 result.texcoord[2].x, shadow[0], vertex.position;
DP4 result.texcoord[2].y, shadow[1], vertex.position;
DP4 result.texcoord[2].z, shadow[2], vertex.position;
MOV result.texcoord[2].w, half.y;
XPD up, vertex.normal, vertex.texcoord[1];
DP3 local.x, vertex.texcoord[1], moon;
DP3 local.y, up, moon;
DP3 local.z, vertex.normal, moon;
MAD result.color.primary.xyz, local, half.x, half.x;
SUB to, lantern, vertex.position;
DP3 result.texcoord[3].x, vertex.texcoord[1], to;
DP3 result.texcoord[3].y, up, to;
DP3 result.texcoord[3].z, vertex.normal, to;
MOV result.texcoord[3].w, half.y;
DP3 s.x, to, to;
MAD s.x, -s.x, lantern.w, half.y;
MAX result.color.primary.w, s.x, half.z;
SUB to, eye, vertex.position;
DP3 s.y, to, to;
RSQ s.y, s.y;
MAD to.xyz, to, s.y, moon;
DP3 local.x, vertex.texcoord[1], to;
DP3 local.y, up, to;
DP3 local.z, vertex.normal, to;
DP3 s.z, local, local;
RSQ s.z, s.z;
MUL local.xyz, local, s.z;
MAD result.color.secondary.xyz, local, half.x, half.x;
DP4 s.w, depth, vertex.position;
MOV result.fogcoord.x, -s.w;
END
)";
// For the light of the torches, which has to end up at exactly the same depth
constexpr const char *WARM_PROGRAM = R"(!!ARBvp1.0
PARAM mvp[4] = { state.matrix.mvp };
DP4 result.position.x, mvp[0], vertex.position;
DP4 result.position.y, mvp[1], vertex.position;
DP4 result.position.z, mvp[2], vertex.position;
DP4 result.position.w, mvp[3], vertex.position;
MOV result.texcoord[0], vertex.texcoord[0];
MOV result.color, vertex.color;
END
)";
GLuint program, warmProgram;

bool LoadProgram(GLuint &made, const char *text)
{
    glGenProgramsARB(1, &made);
    glBindProgramARB(GL_VERTEX_PROGRAM_ARB, made);
    glProgramStringARB(GL_VERTEX_PROGRAM_ARB, GL_PROGRAM_FORMAT_ASCII_ARB, static_cast<GLsizei>(std::strlen(text)), text);
    GLint wrong = -1;
    glGetIntegerv(GL_PROGRAM_ERROR_POSITION_ARB, &wrong);
    if (wrong != -1)
        std::printf("snake-byte: program: %s\n", reinterpret_cast<const char *>(glGetString(GL_PROGRAM_ERROR_STRING_ARB)));
    return wrong == -1;
}

void SetEnvironment(GLuint which, Vector3 value, float w)
{
    glProgramEnvParameter4fARB(GL_VERTEX_PROGRAM_ARB, which, value.x, value.y, value.z, w);
}

// --- The register combiners: what happens to each dot

struct Input {
    GLenum source, mapping, part;
};
constexpr Input Colour(GLenum source) { return {source, GL_UNSIGNED_IDENTITY_NV, GL_RGB}; }
constexpr Input Direction(GLenum source) { return {source, GL_EXPAND_NORMAL_NV, GL_RGB}; }
constexpr Input Alpha(GLenum source) { return {source, GL_UNSIGNED_IDENTITY_NV, GL_ALPHA}; }
constexpr Input Blue(GLenum source) { return {source, GL_UNSIGNED_IDENTITY_NV, GL_BLUE}; }
constexpr Input NONE{GL_ZERO, GL_UNSIGNED_IDENTITY_NV, GL_RGB}, ONE{GL_ZERO, GL_UNSIGNED_INVERT_NV, GL_RGB};
constexpr Input NO_ALPHA{GL_ZERO, GL_UNSIGNED_IDENTITY_NV, GL_ALPHA};

struct Outputs {
    GLenum first = GL_DISCARD_NV, second = GL_DISCARD_NV, sum = GL_DISCARD_NV;
    GLenum scale = GL_NONE;
    bool dots = false;
};

void Stage(int stage, GLenum portion, Input a, Input b, Input c, Input d, Outputs outputs)
{
    auto combiner = static_cast<GLenum>(GL_COMBINER0_NV + stage);
    const Input inputs[4] = {a, b, c, d};
    for (int i = 0; i < 4; i++)
        glCombinerInputNV(combiner, portion, static_cast<GLenum>(GL_VARIABLE_A_NV + i), inputs[i].source, inputs[i].mapping, inputs[i].part);
    GLboolean dot = outputs.dots ? GL_TRUE : GL_FALSE;
    glCombinerOutputNV(combiner, portion, outputs.first, outputs.second, outputs.sum, outputs.scale, GL_NONE, dot, dot, GL_FALSE);
}

void Constant(int stage, GLenum which, Vector3 colour)
{
    const GLfloat value[4] = {std::min(colour.x, 1.0f), std::min(colour.y, 1.0f), std::min(colour.z, 1.0f), 1.0f};
    glCombinerStageParameterfvNV(static_cast<GLenum>(GL_COMBINER0_NV + stage), which, value);
}

void PassOn(GLenum source)
{
    for (GLenum variable : {GL_VARIABLE_A_NV, GL_VARIABLE_B_NV, GL_VARIABLE_C_NV, GL_VARIABLE_E_NV, GL_VARIABLE_F_NV})
        glFinalCombinerInputNV(variable, GL_ZERO, GL_UNSIGNED_IDENTITY_NV, GL_RGB);
    glFinalCombinerInputNV(GL_VARIABLE_D_NV, source, GL_UNSIGNED_IDENTITY_NV, GL_RGB);
    glFinalCombinerInputNV(GL_VARIABLE_G_NV, GL_ZERO, GL_UNSIGNED_INVERT_NV, GL_ALPHA);
}

struct Light {
    Vector3 moon, lantern, around, shine;
};

// Unit 0 is the relief with the shine in alpha, 1 the colours, 2 the moon's shadows and 3 the directions.
void SetUpLight(const Light &light)
{
    constexpr GLenum RELIEF = GL_TEXTURE0_ARB, COLOURS = GL_TEXTURE1_ARB, SHADOWS = GL_TEXTURE2_ARB, TO_LANTERN = GL_TEXTURE3_ARB;
    constexpr GLenum FIRST = GL_PRIMARY_COLOR_NV, SECOND = GL_SECONDARY_COLOR_NV, A = GL_SPARE0_NV, B = GL_SPARE1_NV;
    glCombinerParameteriNV(GL_NUM_GENERAL_COMBINERS_NV, 7);
    glEnable(GL_PER_STAGE_CONSTANTS_NV);
    // 0: how much the dot faces the moon, and the middle between moon and eye. The lantern gets weaker with the square
    Stage(0, GL_RGB, Direction(RELIEF), Direction(FIRST), Direction(RELIEF), Direction(SECOND), {.first = A, .second = B, .dots = true});
    Stage(0, GL_ALPHA, Alpha(FIRST), Alpha(FIRST), NO_ALPHA, NO_ALPHA, {.first = A});
    // 1: how much it faces the lantern. The shine to the power of 2, and the moon behind the shadows
    Stage(1, GL_RGB, Direction(RELIEF), Direction(TO_LANTERN), NONE, NONE, {.first = TO_LANTERN, .dots = true});
    Stage(1, GL_ALPHA, Blue(B), Blue(B), Blue(A), Blue(SHADOWS), {.first = B, .second = FIRST});
    // 2: the lantern's strength. 4, and which part of the shine is not in a shadow
    Stage(2, GL_RGB, Colour(TO_LANTERN), Alpha(A), NONE, NONE, {.first = TO_LANTERN});
    Stage(2, GL_ALPHA, Alpha(B), Alpha(B), Blue(SHADOWS), Alpha(RELIEF), {.first = B, .second = A});
    // 3: both lights in their colours. 8
    Stage(3, GL_RGB, Colour(TO_LANTERN), Colour(GL_CONSTANT_COLOR0_NV), Alpha(FIRST), Colour(GL_CONSTANT_COLOR1_NV), {.sum = A});
    Stage(3, GL_ALPHA, Alpha(B), Alpha(B), NO_ALPHA, NO_ALPHA, {.first = B});
    Constant(3, GL_CONSTANT_COLOR0_NV, light.lantern);
    Constant(3, GL_CONSTANT_COLOR1_NV, light.moon);
    // 4: and what comes from everywhere. 16
    Stage(4, GL_RGB, Colour(A), ONE, Colour(GL_CONSTANT_COLOR0_NV), ONE, {.sum = A});
    Stage(4, GL_ALPHA, Alpha(B), Alpha(B), NO_ALPHA, NO_ALPHA, {.first = B});
    Constant(4, GL_CONSTANT_COLOR0_NV, light.around);
    // 5: on the colours of the stone, twice as bright. The shine where there is no shadow
    Stage(5, GL_RGB, Colour(A), Colour(COLOURS), NONE, NONE, {.first = A, .scale = GL_SCALE_BY_TWO_NV});
    Stage(5, GL_ALPHA, Alpha(B), Alpha(A), NO_ALPHA, NO_ALPHA, {.first = B});
    // 6: together
    Stage(6, GL_RGB, Colour(A), ONE, Alpha(B), Colour(GL_CONSTANT_COLOR0_NV), {.sum = A});
    Stage(6, GL_ALPHA, NO_ALPHA, NO_ALPHA, NO_ALPHA, NO_ALPHA, {});
    Constant(6, GL_CONSTANT_COLOR0_NV, light.shine);
    // and the mist in front of it
    glFinalCombinerInputNV(GL_VARIABLE_A_NV, GL_FOG, GL_UNSIGNED_IDENTITY_NV, GL_ALPHA);
    glFinalCombinerInputNV(GL_VARIABLE_B_NV, A, GL_UNSIGNED_IDENTITY_NV, GL_RGB);
    glFinalCombinerInputNV(GL_VARIABLE_C_NV, GL_FOG, GL_UNSIGNED_IDENTITY_NV, GL_RGB);
    glFinalCombinerInputNV(GL_VARIABLE_D_NV, GL_ZERO, GL_UNSIGNED_IDENTITY_NV, GL_RGB);
    glFinalCombinerInputNV(GL_VARIABLE_E_NV, GL_ZERO, GL_UNSIGNED_IDENTITY_NV, GL_RGB);
    glFinalCombinerInputNV(GL_VARIABLE_F_NV, GL_ZERO, GL_UNSIGNED_IDENTITY_NV, GL_RGB);
    glFinalCombinerInputNV(GL_VARIABLE_G_NV, GL_ZERO, GL_UNSIGNED_INVERT_NV, GL_ALPHA);
}

// --- Pictures that are drawn into

struct Target {
    GLuint texture = 0, depth = 0, framebuffer = 0;
    int width = 0, height = 0;
};
Target glowing, across, blurred;

bool MakeTarget(Target &target, int targetWidth, int targetHeight)
{
    target.width = targetWidth;
    target.height = targetHeight;
    glGenTextures(1, &target.texture);
    glBindTexture(GL_TEXTURE_2D, target.texture);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, targetWidth, targetHeight, 0, GL_BGRA, GL_UNSIGNED_BYTE, nullptr);
    glGenFramebuffersEXT(1, &target.framebuffer);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, target.framebuffer);
    glFramebufferTexture2DEXT(GL_FRAMEBUFFER_EXT, GL_COLOR_ATTACHMENT0_EXT, GL_TEXTURE_2D, target.texture, 0);
    bool complete = glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT) == GL_FRAMEBUFFER_COMPLETE_EXT;
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
    return complete;
}

// --- The moon's shadows

constexpr int SHADOWS = 1024;
constexpr float DEPTH_UNITS = 16777215.0f;
constexpr float SHADOW_X = 16.6f, SHADOW_Y = 15.6f, SHADOW_FAR = 60.0f;
GLuint shadowMap, shadowFramebuffer;
Matrix4 toShadow;
const Vector3 TO_MOON = Normalize(Vector3{-0.52f, 1.0f, -0.42f});

bool MakeShadowMap()
{
    glGenTextures(1, &shadowMap);
    glBindTexture(GL_TEXTURE_2D, shadowMap);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_MODE, GL_COMPARE_R_TO_TEXTURE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_FUNC, GL_LEQUAL);
    glTexParameteri(GL_TEXTURE_2D, GL_DEPTH_TEXTURE_MODE, GL_LUMINANCE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_DEPTH_COMPONENT24, SHADOWS, SHADOWS, 0, GL_DEPTH_COMPONENT, GL_UNSIGNED_INT, nullptr);
    glGenFramebuffersEXT(1, &shadowFramebuffer);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, shadowFramebuffer);
    glFramebufferTexture2DEXT(GL_FRAMEBUFFER_EXT, GL_DEPTH_ATTACHMENT_EXT, GL_TEXTURE_2D, shadowMap, 0);
    glDrawBuffer(GL_NONE);
    glReadBuffer(GL_NONE);
    bool complete = glCheckFramebufferStatusEXT(GL_FRAMEBUFFER_EXT) == GL_FRAMEBUFFER_COMPLETE_EXT;
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
    return complete;
}

Matrix4 PlaceApple(const Apple &apple)
{
    return xodk::math::MakeTranslation(apple.at) * xodk::math::MakeRotationY(apple.turn) *
           xodk::math::MakeScaling(Vector3{apple.size, apple.size, apple.size});
}

// The bars of the entrance, 0, and the exit, 1. False if they are in the ground.
bool PlaceGate(const Scene &scene, int which, Matrix4 &place)
{
    float shut = which == 0 ? scene.shutIn : scene.shutOut;
    if (shut <= 0.02f)
        return false;
    place = xodk::math::MakeTranslation(Vector3{art::CELL_X(DOOR), 1.04f * (shut - 1.0f), art::CELL_Z(which == 0 ? HEIGHT : 1)});
    return true;
}

void DrawShadows(const Scene &scene)
{
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, shadowFramebuffer);
    glViewport(0, 0, SHADOWS, SHADOWS);
    glClear(GL_DEPTH_BUFFER_BIT);
    Matrix4 from = xodk::math::MakeLookAt(TO_MOON * 30.0f, Vector3{0, 0, 0}, Vector3{0, 0, -1});
    Matrix4 box{};
    box.columns[0] = {1.0f / SHADOW_X, 0, 0, 0};
    box.columns[1] = {0, 1.0f / SHADOW_Y, 0, 0};
    box.columns[2] = {0, 0, -2.0f / (SHADOW_FAR - 1.0f), 0};
    box.columns[3] = {0, 0, -(SHADOW_FAR + 1.0f) / (SHADOW_FAR - 1.0f), 1};
    glMatrixMode(GL_PROJECTION);
    glLoadMatrixf(box.Data());
    constexpr float HALF = SHADOWS * 0.5f, HALF_DEPTH = DEPTH_UNITS * 0.5f;
    toShadow = xodk::math::MakeTranslation(Vector3{HALF, HALF, HALF_DEPTH}) * xodk::math::MakeScaling(Vector3{HALF, HALF, HALF_DEPTH}) * box * from;
    glMatrixMode(GL_MODELVIEW);
    glLoadMatrixf(from.Data());
    glEnable(GL_POLYGON_OFFSET_FILL);
    glPolygonOffset(2.0f, 4.0f);
    DrawFaces(floors[scene.maze].walls, PLACES);
    glDisable(GL_CULL_FACE);
    if (scene.snake) {
        DrawBody(PLACES);
        if (!scene.headHidden) {
            glLoadMatrixf((from * scene.head).Data());
            DrawFaces(headShape, PLACES);
        }
    }
    for (const Apple &apple : scene.apples) {
        glLoadMatrixf((from * PlaceApple(apple)).Data());
        DrawFaces(appleShape, PLACES);
    }
    for (int which = 0; which < 2; which++) {
        Matrix4 place;
        if (!PlaceGate(scene, which, place))
            continue;
        glLoadMatrixf((from * place).Data());
        DrawFaces(gateShape, PLACES);
    }
    glEnable(GL_CULL_FACE);
    glDisable(GL_POLYGON_OFFSET_FILL);
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, 0);
    glViewport(0, 0, width, height);
}

// --- The picture

constexpr Vector3 NIGHT{0.020f, 0.030f, 0.062f};

// Puts everything that comes from the world into the space of what is drawn next.
void Place(const Scene &scene, const Matrix4 &model)
{
    Matrix4 back = xodk::math::Invert(model);
    Vector4 moon = xodk::math::Transform(back, Vector4{TO_MOON.x, TO_MOON.y, TO_MOON.z, 0});
    Matrix4 lookup = toShadow * model;
    const float *columns = lookup.Data();
    for (GLuint row = 0; row < 4; row++)
        glProgramEnvParameter4fARB(GL_VERTEX_PROGRAM_ARB, SHADOW + row, columns[row], columns[4 + row], columns[8 + row], columns[12 + row]);
    SetEnvironment(MOON, Normalize(Vector3{moon.x, moon.y, moon.z}), 0);
    SetEnvironment(EYE, xodk::math::TransformPoint(back, scene.eye), 0);
    float size = xodk::math::Length(Vector3{model.columns[0].x, model.columns[0].y, model.columns[0].z});
    SetEnvironment(LANTERN, xodk::math::TransformPoint(back, scene.lantern), size * size / (scene.reach * scene.reach));
    glLoadMatrixf((view * model).Data());
}

void Use(const Material &material)
{
    Unit(0, material.relief);
    Unit(1, material.colours);
}

void DrawLit(const Scene &scene)
{
    glEnable(GL_FOG);
    glFogi(GL_FOG_MODE, GL_LINEAR);
    glFogf(GL_FOG_START, 46.0f);
    glFogf(GL_FOG_END, 86.0f);
    const GLfloat mist[4] = {NIGHT.x, NIGHT.y, NIGHT.z, 1};
    glFogfv(GL_FOG_COLOR, mist);
    Unit(2, shadowMap);
    glActiveTexture(GL_TEXTURE3);
    glBindTexture(GL_TEXTURE_CUBE_MAP, pictures.directions);
    glEnable(GL_TEXTURE_CUBE_MAP);
    glActiveTexture(GL_TEXTURE0);
    glBindProgramARB(GL_VERTEX_PROGRAM_ARB, program);
    glEnable(GL_VERTEX_PROGRAM_ARB);
    glEnable(GL_REGISTER_COMBINERS_NV);

    Vector3 moon = Vector3{0.60f * scene.tint.x, 0.66f * scene.tint.y, 0.84f * scene.tint.z} * scene.moon;
    Vector3 around = Vector3{0.105f * scene.tint.x, 0.125f * scene.tint.y, 0.20f * scene.tint.z};
    if (scene.snake) {
        SetUpLight({moon, scene.lanternColour * 0.4f, around + Vector3{0.10f, 0.12f, 0.08f}, {0.55f, 0.75f, 0.60f}});
        Use(pictures.scales);
        if (!scene.headHidden) {
            Place(scene, scene.head);
            DrawFaces(headShape, LIT);
        }
        Place(scene, xodk::math::MakeIdentity());
        DrawBody(LIT);
    }
    if (!scene.apples.empty()) {
        SetUpLight({moon, scene.lanternColour * 0.5f, around + Vector3{0.20f, 0.10f, 0.08f}, {1.0f, 1.0f, 1.0f}});
        Use(pictures.apple);
        for (const Apple &apple : scene.apples) {
            Place(scene, PlaceApple(apple));
            DrawFaces(appleShape, LIT);
        }
        Use(pictures.leaf);
        glDisable(GL_CULL_FACE);
        for (const Apple &apple : scene.apples) {
            Place(scene, PlaceApple(apple));
            DrawFaces(leafShape, LIT);
        }
        glEnable(GL_CULL_FACE);
    }
    SetUpLight({moon, scene.lanternColour, around, {0.42f, 0.50f, 0.66f}});
    Use(pictures.iron);
    for (int which = 0; which < 2; which++) {
        Matrix4 place;
        if (!PlaceGate(scene, which, place))
            continue;
        Place(scene, place);
        DrawFaces(gateShape, LIT);
    }
    const Floor &here = floors[scene.maze], &other = floors[1 - scene.maze];
    Use(stones[here.zone].wall);
    Place(scene, xodk::math::MakeIdentity());
    DrawFaces(here.walls, LIT);
    if (scene.apart <= 0)
        DrawFaces(here.landing, LIT);
    Use(stones[here.zoneAbove].wall);
    DrawFaces(here.above, LIT);
    Matrix4 below = xodk::math::MakeTranslation(Vector3{0, -art::RISE, art::NEXT_Z});
    if (scene.apart > 0) {
        Use(stones[other.zone].wall);
        Place(scene, below);
        DrawFaces(other.walls, LIT);
        Place(scene, xodk::math::MakeIdentity());
    }
    SetUpLight({moon * 0.9f, scene.lanternColour, around, {0.30f, 0.38f, 0.55f}});
    Use(stones[here.zone].floor);
    DrawFaces(here.ground, LIT);
    if (scene.apart > 0) {
        Use(stones[other.zone].floor);
        Place(scene, below);
        DrawFaces(other.ground, LIT);
    }

    glDisable(GL_REGISTER_COMBINERS_NV);
    glDisable(GL_PER_STAGE_CONSTANTS_NV);
    glDisable(GL_VERTEX_PROGRAM_ARB);
    glDisable(GL_FOG);
    glActiveTexture(GL_TEXTURE3);
    glDisable(GL_TEXTURE_CUBE_MAP);
    Unit(2, 0);
    Unit(1, 0);
    Unit(0, 0);
}

float Flicker(float seconds, int which)
{
    float w = static_cast<float>(which) * 1.7f;
    return 0.80f + 0.10f * std::sin(seconds * 9.1f + w) + 0.07f * std::sin(seconds * 17.3f + w * 2.0f) + 0.05f * std::sin(seconds * 31.7f + w * 3.0f);
}

// What the torches light, once more on top of it
void DrawWarm(const Scene &scene)
{
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE);
    glDepthFunc(GL_LEQUAL);
    glDepthMask(GL_FALSE);
    float light = Flicker(scene.seconds, 0) * scene.tint.x;
    // the picture times the light of each corner, twice as bright, times the flicker
    glCombinerParameteriNV(GL_NUM_GENERAL_COMBINERS_NV, 2);
    glEnable(GL_PER_STAGE_CONSTANTS_NV);
    Stage(0, GL_RGB, Colour(GL_TEXTURE0_ARB), Colour(GL_PRIMARY_COLOR_NV), NONE, NONE, {.first = GL_SPARE0_NV, .scale = GL_SCALE_BY_TWO_NV});
    Stage(1, GL_RGB, Colour(GL_SPARE0_NV), Colour(GL_CONSTANT_COLOR0_NV), NONE, NONE, {.first = GL_SPARE0_NV});
    for (int stage = 0; stage < 2; stage++)
        Stage(stage, GL_ALPHA, NO_ALPHA, NO_ALPHA, NO_ALPHA, NO_ALPHA, {});
    Constant(1, GL_CONSTANT_COLOR0_NV, {light, light, light});
    PassOn(GL_SPARE0_NV);
    glEnable(GL_REGISTER_COMBINERS_NV);
    glLoadMatrixf(view.Data());
    glBindProgramARB(GL_VERTEX_PROGRAM_ARB, warmProgram);
    glEnable(GL_VERTEX_PROGRAM_ARB);
    const Floor &here = floors[scene.maze];
    Unit(0, stones[here.zone].wall.colours);
    DrawFaces(here.walls, WARM);
    Unit(0, stones[here.zone].floor.colours);
    DrawFaces(here.ground, WARM);
    glDisable(GL_VERTEX_PROGRAM_ARB);
    glDisable(GL_REGISTER_COMBINERS_NV);
    glDisable(GL_PER_STAGE_CONSTANTS_NV);
    Unit(0, 0);
    glDepthMask(GL_TRUE);
    glDepthFunc(GL_LESS);
    glDisable(GL_BLEND);
}

// Pictures that always face the player

struct Facing {
    Vector3 right, up;
};

void Sprite(const Facing &facing, Vector3 at, float wide, float high, Vector3 colour, float alpha = 1)
{
    Vector3 right = facing.right * (wide * 0.5f), up = facing.up * (high * 0.5f);
    const Vector3 corners[4] = {at - right - up, at + right - up, at + right + up, at - right + up};
    const float places[4][2] = {{0, 0}, {1, 0}, {1, 1}, {0, 1}};
    glColor4f(colour.x, colour.y, colour.z, alpha);
    for (int i = 0; i < 4; i++) {
        glTexCoord2f(places[i][0], places[i][1]);
        glVertex3f(corners[i].x, corners[i].y, corners[i].z);
    }
}

// Everything that shines by itself: once in the picture, and once in the small one that makes the glow
void DrawShining(const Scene &scene, bool forGlow)
{
    Facing facing{{view.columns[0].x, view.columns[1].x, view.columns[2].x}, {view.columns[0].y, view.columns[1].y, view.columns[2].y}};
    Facing standing{facing.right, Normalize(Vector3{0, 1, 0} + facing.up * 0.7f)};
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE);
    glDepthMask(GL_FALSE);
    glDisable(GL_CULL_FACE);
    glLoadMatrixf(view.Data());

    // the flames of the torches
    Unit(0, pictures.flame);
    glBegin(GL_QUADS);
    int number = 0;
    for (int floor = 0; floor < 2; floor++) {
        if (floor == 1 && scene.apart <= 0)
            break;
        const Floor &here = floors[floor == 0 ? scene.maze : 1 - scene.maze];
        for (const art::Torch &torch : here.torches) {
            float light = Flicker(scene.seconds, ++number);
            Vector3 at = torch.at + (floor == 0 ? Vector3{0, 0, 0} : Vector3{0, -art::RISE, art::NEXT_Z});
            Sprite(standing, at + Vector3{0, 0.18f * light, 0}, 0.75f, 1.45f * light, Vector3{light, light, light});
        }
    }
    glEnd();

    Unit(0, pictures.glow);
    glBegin(GL_QUADS);
    // the snake's eyes
    if (scene.snake && !scene.headHidden) {
        for (float side : {-1.0f, 1.0f}) {
            Vector3 at = xodk::math::TransformPoint(scene.head, Vector3{side * 0.29f, 0.60f, -0.20f});
            Sprite(facing, at, 0.30f, 0.30f, {1.0f, 0.85f, 0.10f});
            Sprite(facing, at, 0.16f, 0.16f, {1.0f, 1.0f, 0.6f});
        }
    }
    for (const Spark &spark : scene.sparks)
        Sprite(facing, spark.at, spark.size, spark.size, spark.colour);
    for (const Apple &apple : scene.apples)
        Sprite(facing, apple.at, 1.7f * apple.size, 1.7f * apple.size, forGlow ? Vector3{0.40f, 0.05f, 0.03f} : Vector3{0.16f, 0.02f, 0.01f});
    glEnd();

    // the light on the stairs that the snake comes from and goes to
    for (int which = 0; which < 2; which++) {
        float light = which == 0 ? scene.lightIn : scene.lightOut;
        if (light <= 0)
            continue;
        light *= 0.86f + 0.10f * std::sin(scene.seconds * 5.0f) + 0.04f * std::sin(scene.seconds * 13.0f);
        const float x = art::CELL_X(DOOR), row = which == 0 ? art::LIGHT_IN : art::LIGHT_OUT;
        const float z = art::CELL_Z(row), ground = art::GroundAt(row);
        Unit(0, pictures.glow);
        glBegin(GL_QUADS);
        Sprite(standing, {x, ground + 0.8f, z + 0.1f}, 3.4f, 3.6f, Vector3{0.20f, 0.62f, 0.10f} * light);
        Sprite(facing, {x, ground + 0.6f, z}, 1.7f, 1.7f, Vector3{0.55f, 0.95f, 0.40f} * light);
        // its shine on the ground of the doorway
        float door = which == 0 ? static_cast<float>(HEIGHT) : 1.0f, away = which == 0 ? -1.0f : 1.0f;
        glColor3f(0.10f * light, 0.42f * light, 0.05f * light);
        const float places[4][2] = {{0, 1}, {1, 1}, {1, 0}, {0, 0}};
        for (const auto &place : places) {
            glTexCoord2f(place[0], place[1]);
            glVertex3f(x + (place[0] - 0.5f) * 3.4f, 0.03f, art::CELL_Z(door) + away * 0.6f + (place[1] - 0.5f) * 4.2f);
        }
        glEnd();
        Unit(0, 0);
        glBegin(GL_QUADS);
        glColor3f(0.35f * light, 0.95f * light, 0.20f * light);
        glVertex3f(x - 0.62f, ground, z);
        glVertex3f(x + 0.62f, ground, z);
        glColor3f(0, 0, 0);
        glVertex3f(x + 0.62f, ground + 2.0f, z);
        glVertex3f(x - 0.62f, ground + 2.0f, z);
        glEnd();
    }
    Unit(0, 0);
    glEnable(GL_CULL_FACE);
    glDepthMask(GL_TRUE);
    glDisable(GL_BLEND);
}

void DrawTongue(const Scene &scene)
{
    if (!scene.snake || scene.headHidden || scene.tongue <= 0)
        return;
    glDisable(GL_CULL_FACE);
    glLoadMatrixf((view * scene.head).Data());
    float out = -0.52f - 0.42f * scene.tongue;
    glColor3f(0.85f, 0.08f, 0.16f);
    glBegin(GL_TRIANGLES);
    glVertex3f(-0.035f, 0.27f, -0.50f);
    glVertex3f(0.035f, 0.27f, -0.50f);
    glVertex3f(0.0f, 0.30f, out + 0.10f);
    for (float side : {-1.0f, 1.0f}) {
        glVertex3f(-0.025f, 0.30f, out + 0.14f);
        glVertex3f(0.025f, 0.30f, out + 0.14f);
        glVertex3f(side * 0.10f, 0.34f, out);
    }
    glEnd();
    glEnable(GL_CULL_FACE);
}

void DrawPointers(const Scene &scene)
{
    if (scene.pointers.empty())
        return;
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_CULL_FACE);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE);
    glLoadMatrixf(view.Data());
    glBegin(GL_QUADS);
    for (const Pointer &pointer : scene.pointers) {
        Vector3 right{-pointer.forward.z, 0, pointer.forward.x};
        Vector3 tip = pointer.at + pointer.forward * 0.36f, notch = pointer.at;
        glColor3f(pointer.colour.x, pointer.colour.y, pointer.colour.z);
        for (float side : {-1.0f, 1.0f}) {
            const Vector3 corners[4] = {tip, notch, notch + right * (side * 0.30f) - pointer.forward * 0.28f,
                                        notch + right * (side * 0.42f) - pointer.forward * 0.10f};
            for (Vector3 corner : corners)
                glVertex3f(corner.x, corner.y, corner.z);
        }
    }
    glEnd();
    glDisable(GL_BLEND);
    glEnable(GL_CULL_FACE);
    glEnable(GL_DEPTH_TEST);
}

// On the title there is a sky behind everything, with the moon and a castle far away.
void DrawSky(const Scene &scene)
{
    glDepthMask(GL_FALSE);
    glDisable(GL_CULL_FACE);
    glDisable(GL_DEPTH_TEST);
    // the sky moves along with the eye
    Vector3 eye = scene.eye;
    auto corner = [eye](float x, float y) { glVertex3f(eye.x + x, eye.y + y, eye.z - 80.0f); };
    glLoadMatrixf(view.Data());
    glBegin(GL_QUADS);
    glColor3f(0.075f * scene.sky, 0.130f * scene.sky, 0.260f * scene.sky);
    corner(-120, -14);
    corner(120, -14);
    glColor3f(0.012f, 0.018f, 0.050f);
    corner(120, 52);
    corner(-120, 52);
    glEnd();
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE);
    glPointSize(2.0f);
    glBegin(GL_POINTS);
    for (int i = 0; i < 160; i++) {
        auto dice = [i](unsigned by) { return static_cast<float>((static_cast<unsigned>(i) * by + by / 3u) % 1009u) / 1009.0f; };
        float light = scene.sky * (0.25f + 0.6f * dice(367)) * (0.8f + 0.2f * std::sin(scene.seconds * (1.0f + 2.0f * dice(127)) + static_cast<float>(i)));
        glColor3f(light, light, light);
        corner(-85.0f + 170.0f * dice(631), 6.0f + 42.0f * dice(797));
    }
    glEnd();
    Unit(0, pictures.moon);
    glColor3f(scene.sky, scene.sky, scene.sky);
    glBegin(GL_QUADS);
    const float places[4][2] = {{0, 0}, {1, 0}, {1, 1}, {0, 1}};
    for (const auto &place : places) {
        glTexCoord2f(place[0], place[1]);
        corner(4.0f + 50.0f * place[0], -6.0f + 50.0f * place[1]);
    }
    glEnd();
    // the castle at the end of the way
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    Unit(0, pictures.skyline);
    glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, GL_REPLACE);
    glBegin(GL_QUADS);
    for (const auto &place : places) {
        glTexCoord2f(place[0], place[1]);
        corner(-20.0f + 88.0f * place[0], -13.0f - scene.above + 44.0f * place[1]);
    }
    glEnd();
    glTexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, GL_MODULATE);
    glDisable(GL_BLEND);
    glEnable(GL_DEPTH_TEST);
    glEnable(GL_CULL_FACE);
    glDepthMask(GL_TRUE);
}

// The mist below the castle
void DrawMist(const Scene &scene)
{
    glDepthMask(GL_FALSE);
    glDisable(GL_CULL_FACE);
    // two layers of clouds that drift past each other
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE);
    Unit(0, pictures.mist);
    glLoadMatrixf(view.Data());
    for (int layer = 0; layer < 2; layer++) {
        float y = -11.0f + 3.5f * static_cast<float>(layer), drift = scene.seconds * (layer == 0 ? 0.006f : -0.009f);
        float light = (layer == 0 ? 0.10f : 0.055f) * scene.tint.x;
        glBegin(GL_QUADS);
        const float places[4][2] = {{-1, 1}, {1, 1}, {1, -1}, {-1, -1}};
        for (const auto &place : places) {
            glColor3f(0.55f * light, 0.75f * light, 1.25f * light);
            float x = place[0] * 90.0f, z = place[1] * 90.0f;
            glTexCoord2f(x / 34.0f + drift, z / 34.0f + drift * 0.4f);
            glVertex3f(x, y, z);
        }
        glEnd();
    }
    Unit(0, 0);
    glDisable(GL_BLEND);
    glEnable(GL_CULL_FACE);
    glDepthMask(GL_TRUE);
}

// --- The glow: what shines, small and blurred, on top of the picture

void BeginFlat(const Target *target)
{
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, target != nullptr ? target->framebuffer : 0);
    glViewport(0, 0, target != nullptr ? target->width : width, target != nullptr ? target->height : height);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, 1, 0, 1, -1, 1);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();
    glDisable(GL_DEPTH_TEST);
}

void EndFlat()
{
    glEnable(GL_DEPTH_TEST);
    glMatrixMode(GL_PROJECTION);
    glLoadMatrixf(projection.Data());
    glMatrixMode(GL_MODELVIEW);
}

void Quad(const float moves[4][2])
{
    const float corners[4][2] = {{0, 0}, {1, 0}, {1, 1}, {0, 1}};
    glBegin(GL_QUADS);
    for (const auto &corner : corners) {
        for (int unit = 0; unit < 4; unit++)
            glMultiTexCoord2f(static_cast<GLenum>(GL_TEXTURE0 + unit), corner[0] + moves[unit][0], corner[1] + moves[unit][1]);
        glVertex2f(corner[0], corner[1]);
    }
    glEnd();
}

void Blur(const Target &from, const Target &to, const float taps[4], float x, float y)
{
    BeginFlat(&to);
    for (int unit = 0; unit < 4; unit++)
        Unit(unit, from.texture);
    glCombinerParameteriNV(GL_NUM_GENERAL_COMBINERS_NV, 3);
    Stage(0, GL_RGB, Colour(GL_TEXTURE0_ARB), ONE, Colour(GL_TEXTURE1_ARB), ONE, {.sum = GL_SPARE0_NV, .scale = GL_SCALE_BY_ONE_HALF_NV});
    Stage(1, GL_RGB, Colour(GL_TEXTURE2_ARB), ONE, Colour(GL_TEXTURE3_ARB), ONE, {.sum = GL_SPARE1_NV, .scale = GL_SCALE_BY_ONE_HALF_NV});
    Stage(2, GL_RGB, Colour(GL_SPARE0_NV), ONE, Colour(GL_SPARE1_NV), ONE, {.sum = GL_SPARE0_NV, .scale = GL_SCALE_BY_ONE_HALF_NV});
    for (int stage = 0; stage < 3; stage++)
        Stage(stage, GL_ALPHA, NO_ALPHA, NO_ALPHA, NO_ALPHA, NO_ALPHA, {});
    PassOn(GL_SPARE0_NV);
    glEnable(GL_REGISTER_COMBINERS_NV);
    float moves[4][2];
    for (int unit = 0; unit < 4; unit++) {
        moves[unit][0] = taps[unit] * x / static_cast<float>(from.width);
        moves[unit][1] = taps[unit] * y / static_cast<float>(from.height);
    }
    Quad(moves);
    glDisable(GL_REGISTER_COMBINERS_NV);
    EndFlat();
}

void DrawGlow(const Scene &scene)
{
    glBindFramebufferEXT(GL_FRAMEBUFFER_EXT, glowing.framebuffer);
    glViewport(0, 0, glowing.width, glowing.height);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glDisable(GL_DEPTH_TEST);
    DrawShining(scene, true);
    glEnable(GL_DEPTH_TEST);
    static const float ACROSS_TAPS[4] = {-3.0f, -1.0f, 1.0f, 3.0f}, DOWN_TAPS[4] = {-2.5f, -0.5f, 0.5f, 2.5f};
    Blur(glowing, across, ACROSS_TAPS, 1, 0);
    Blur(across, blurred, DOWN_TAPS, 0, 1);
    Blur(blurred, across, DOWN_TAPS, 1, 0);
    Blur(across, blurred, DOWN_TAPS, 0, 1);
    BeginFlat(nullptr);
    Unit(0, blurred.texture);
    for (int unit = 1; unit < 4; unit++)
        Unit(unit, 0);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE);
    glColor3f(0.9f, 0.9f, 0.9f);
    static const float STILL[4][2] = {};
    Quad(STILL);
    glDisable(GL_BLEND);
    Unit(0, 0);
    EndFlat();
}

// Darker towards the corners, and black between two games
void DrawDark(float dark)
{
    BeginFlat(nullptr);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ZERO, GL_SRC_COLOR);
    constexpr int CELLS = 8;
    auto corner = [dark](int x, int y) {
        float u = static_cast<float>(x) / CELLS, v = static_cast<float>(y) / CELLS;
        float far = std::hypot((u - 0.5f) * 1.9f, (v - 0.5f) * 1.7f);
        float light = (1.0f - 0.55f * std::clamp((far - 0.62f) / 0.7f, 0.0f, 1.0f)) * (1.0f - dark);
        glColor3f(light, light, light);
        glVertex2f(u, v);
    };
    glBegin(GL_QUADS);
    for (int y = 0; y < CELLS; y++) {
        for (int x = 0; x < CELLS; x++) {
            corner(x, y);
            corner(x + 1, y);
            corner(x + 1, y + 1);
            corner(x, y + 1);
        }
    }
    glEnd();
    glDisable(GL_BLEND);
    EndFlat();
}

}  // namespace

bool Start()
{
    const SDL_GLAttr attributes[6] = {SDL_GL_RED_SIZE, SDL_GL_GREEN_SIZE, SDL_GL_BLUE_SIZE, SDL_GL_ALPHA_SIZE, SDL_GL_DEPTH_SIZE, SDL_GL_STENCIL_SIZE};
    const int bits[6] = {8, 8, 8, 0, 24, 8};
    for (int i = 0; i < 6; i++)
        SDL_GL_SetAttribute(attributes[i], bits[i]);
    // 720 lines if the television can show them
    width = 640;
    height = 480;
    int count = 0;
    SDL_DisplayMode **modes = SDL_GetFullscreenDisplayModes(SDL_GetPrimaryDisplay(), &count);
    for (int i = 0; i < count; i++) {
        if (modes[i]->w == 1280 && modes[i]->h == 720 && !SMALL_SCREEN) {
            width = 1280;
            height = 720;
        }
    }
    SDL_free(modes);
    // Two buffers instead of three: no finished picture waits behind another one, so what the thumbs do is seen a picture
    // earlier.
    SDL_SetHint(SDL_HINT_VIDEO_DOUBLE_BUFFER, "1");
    window = SDL_CreateWindow("Snake-Byte", width, height, SDL_WINDOW_OPENGL);
    context = window != nullptr ? SDL_GL_CreateContext(window) : nullptr;
    if (context == nullptr) {
        std::printf("snake-byte: %s\n", SDL_GetError());
        return false;
    }
    SDL_GL_SetSwapInterval(1);

    // black at once, while everything is made
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    SDL_GL_SwapWindow(window);

    if (!MakeShadowMap() || !MakeTarget(glowing, width / 4, height / 4) || !MakeTarget(across, width / 8, height / 8) ||
        !MakeTarget(blurred, width / 8, height / 8) || !LoadProgram(program, PROGRAM) ||
        !LoadProgram(warmProgram, WARM_PROGRAM))
        return false;

    std::vector<GLushort> corners;
    corners.reserve(static_cast<size_t>(MOST_FACES) * 6);
    for (int face = 0; face < MOST_FACES; face++) {
        for (int corner : {0, 1, 2, 0, 2, 3})
            corners.push_back(static_cast<GLushort>(face * 4 + corner));
    }
    glGenBuffers(1, &faceCorners);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, faceCorners);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, static_cast<GLsizeiptr>(corners.size() * sizeof(GLushort)), corners.data(), GL_STATIC_DRAW);
    corners.clear();
    for (int ring = 0; ring + 1 < MOST_RINGS; ring++) {
        for (int side = 0; side < SIDES; side++) {
            int here = ring * (SIDES + 1) + side, next = here + SIDES + 1;
            for (int corner : {here, here + 1, next + 1, here, next + 1, next})
                corners.push_back(static_cast<GLushort>(corner));
        }
    }
    glGenBuffers(1, &bodyCorners);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, bodyCorners);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, static_cast<GLsizeiptr>(corners.size() * sizeof(GLushort)), corners.data(), GL_STATIC_DRAW);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, 0);
    glGenBuffers(1, &stream);
    glBindBuffer(GL_ARRAY_BUFFER, stream);
    glBufferData(GL_ARRAY_BUFFER, STREAM_BYTES, nullptr, GL_STREAM_DRAW);
    glBindBuffer(GL_ARRAY_BUFFER, 0);

    Fill(headShape, art::BuildHead());
    Fill(appleShape, art::BuildApple());
    Fill(leafShape, art::BuildLeaf());
    Fill(gateShape, art::BuildGate());
    glEnable(GL_DEPTH_TEST);
    glEnable(GL_CULL_FACE);
    pictures.letters = art::MakeLetters();
    // everything else takes a few seconds
    glClear(GL_COLOR_BUFFER_BIT);
    Text(Across() * 0.5f, 330, 40, {0.35f, 1.0f, 0.12f}, 0.8f, "SNAKE-BYTE", Align::MIDDLE);
    SDL_GL_SwapWindow(window);
    Finish(0);
    pictures.scales = art::MakeScales();
    pictures.apple = art::MakeAppleSkin();
    pictures.iron = art::MakePlain(0.20f, 0.21f, 0.25f, 1.0f);
    pictures.leaf = art::MakePlain(0.22f, 0.50f, 0.10f, 0.3f);
    pictures.glow = art::MakeGlow();
    pictures.flame = art::MakeFlame();
    pictures.mist = art::MakeMist();
    pictures.moon = art::MakeMoon();
    pictures.skyline = art::MakeSkyline();
    pictures.directions = MakeDirections();
    statistics = gl::CreateFrameStatistics({.reportSeconds = 5.0f, .name = "snake-byte"});
    return true;
}

int Width() { return width; }
int Height() { return height; }

void Prepare(int zone)
{
    // one step is about 2 ms of work, and there is time for that in every picture
    CutStones(zone, 1);
}

void SetMaze(int which, const art::Maze &maze, int zone, int zoneAbove)
{
    Finish(zone);
    floors[which].zone = zone;
    floors[which].zoneAbove = cut[zoneAbove] ? zoneAbove : zone;
    Fill(floors[which].ground, maze.floor);
    Fill(floors[which].walls, maze.walls);
    Fill(floors[which].above, maze.above);
    Fill(floors[which].landing, maze.landing);
    floors[which].torches = maze.torches;
}

void Draw(const Scene &scene)
{
    gl::BeginFrame(statistics);
    view = xodk::math::MakeLookAt(scene.eye, scene.target, Vector3{0, 1, 0});
    constexpr float NEAR = 1.0f, FAR = 160.0f;
    float up = std::tan(scene.view * 0.5f) * NEAR, right = up * static_cast<float>(width) / static_cast<float>(height);
    projection = Matrix4{};
    projection.columns[0].x = NEAR / right;
    projection.columns[1].y = NEAR / up;
    projection.columns[2].z = -(FAR + NEAR) / (FAR - NEAR);
    projection.columns[2].w = -1;
    projection.columns[3].z = -2.0f * FAR * NEAR / (FAR - NEAR);

    if (scene.snake)
        BuildBody(scene.rings);
    DrawShadows(scene);
    glMatrixMode(GL_PROJECTION);
    glLoadMatrixf(projection.Data());
    glMatrixMode(GL_MODELVIEW);
    glClearColor(NIGHT.x, NIGHT.y, NIGHT.z, 1);
    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT | GL_STENCIL_BUFFER_BIT);
    if (scene.sky > 0)
        DrawSky(scene);
    DrawLit(scene);
    DrawMist(scene);
    DrawTongue(scene);
    DrawWarm(scene);
    DrawPointers(scene);
    DrawShining(scene, false);
    DrawGlow(scene);
    DrawDark(scene.dark);
}

float Across()
{
    return 720.0f * static_cast<float>(width) / static_cast<float>(height);
}

bool Project(Vector3 point, float &x, float &y)
{
    Vector4 clip = xodk::math::Transform(projection, xodk::math::Transform(view, Vector4{point.x, point.y, point.z, 1}));
    if (clip.w < 0.5f)
        return false;
    x = (clip.x / clip.w * 0.5f + 0.5f) * Across();
    y = (0.5f - clip.y / clip.w * 0.5f) * 720.0f;
    return true;
}

namespace {

void BeginText()
{
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, Across(), 720, 0, -1, 1);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();
    glDisable(GL_DEPTH_TEST);
    glDisable(GL_CULL_FACE);
    glEnable(GL_BLEND);
}

void EndText()
{
    glDisable(GL_BLEND);
    glEnable(GL_CULL_FACE);
    glEnable(GL_DEPTH_TEST);
    glMatrixMode(GL_PROJECTION);
    glLoadMatrixf(projection.Data());
    glMatrixMode(GL_MODELVIEW);
}

// Everything flat waits here, because one large drawing costs a small part of what a hundred small ones do. The colour of
// a shape has its alpha in it already: with an alpha of 0 it is light, that is added to what is there.
struct Flat {
    float x, y;
    uint8_t colour[4];
};
struct Glyph {
    float x, y, s, t;
    uint8_t glow[4], line[4];
};
std::vector<Flat> flats;
std::vector<Glyph> glyphs;

uint8_t Byte(float value)
{
    return static_cast<uint8_t>(std::clamp(value, 0.0f, 1.0f) * 255.0f + 0.5f);
}

Flat MakeFlat(float x, float y, Vector3 colour, float strength, float alpha)
{
    return {x, y, {Byte(colour.x * strength), Byte(colour.y * strength), Byte(colour.z * strength), Byte(alpha)}};
}

// First the shapes, and the letters on top of them.
void Flush()
{
    if (flats.empty() && glyphs.empty())
        return;
    BeginText();
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    glEnableClientState(GL_VERTEX_ARRAY);
    glEnableClientState(GL_COLOR_ARRAY);
    if (!flats.empty()) {
        glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        glVertexPointer(2, GL_FLOAT, sizeof(Flat), &flats[0].x);
        glColorPointer(4, GL_UNSIGNED_BYTE, sizeof(Flat), flats[0].colour);
        glDrawArrays(GL_QUADS, 0, static_cast<GLsizei>(flats.size()));
    }
    if (!glyphs.empty()) {
        glClientActiveTexture(GL_TEXTURE0);
        glEnableClientState(GL_TEXTURE_COORD_ARRAY);
        glVertexPointer(2, GL_FLOAT, sizeof(Glyph), &glyphs[0].x);
        glTexCoordPointer(2, GL_FLOAT, sizeof(Glyph), &glyphs[0].s);
        // the glow in the colour, and the line in nearly white
        for (int pass = 0; pass < 2; pass++) {
            Unit(0, pass == 0 ? pictures.letters.glow : pictures.letters.lines);
            glBlendFunc(GL_SRC_ALPHA, pass == 0 ? GL_ONE : GL_ONE_MINUS_SRC_ALPHA);
            glColorPointer(4, GL_UNSIGNED_BYTE, sizeof(Glyph), pass == 0 ? glyphs[0].glow : glyphs[0].line);
            glDrawArrays(GL_QUADS, 0, static_cast<GLsizei>(glyphs.size()));
        }
        Unit(0, 0);
        glDisableClientState(GL_TEXTURE_COORD_ARRAY);
    }
    glDisableClientState(GL_COLOR_ARRAY);
    glDisableClientState(GL_VERTEX_ARRAY);
    EndText();
    flats.clear();
    glyphs.clear();
}

}  // namespace

constexpr float GAP = 1.9f;  // between two letters

float TextWidth(float size, const char *text)
{
    float wide = -GAP;
    for (const char *c = text; *c != 0; c++)
        wide += art::LetterWidth(*c) + GAP;
    return wide * size / 6.0f;
}

void Text(float x, float y, float size, Vector3 colour, float alpha, const char *text, Align align)
{
    float unit = size / 6.0f, wide = TextWidth(size, text);
    if (align == Align::MIDDLE)
        x -= wide * 0.5f;
    if (align == Align::RIGHT)
        x -= wide;
    float dots = unit / art::LETTER_UNIT;  // how large a dot of the letters is
    Vector3 ink = colour * 0.45f + Vector3{0.55f, 0.55f, 0.55f};
    Glyph glyph{0, 0, 0, 0, {Byte(colour.x), Byte(colour.y), Byte(colour.z), Byte(alpha * 0.75f)}, {Byte(ink.x), Byte(ink.y), Byte(ink.z), Byte(alpha)}};
    const float side = art::LETTER * dots, y0 = y - art::LETTER_TOP * dots;
    for (const char *c = text; *c != 0; c++) {
        int number = art::LetterNumber(*c);
        if (number >= 0) {
            float x0 = x - art::LETTER_LEFT * dots;
            float s0 = static_cast<float>(number % art::LETTERS_ACROSS) / art::LETTERS_ACROSS, t0 = static_cast<float>(number / art::LETTERS_ACROSS) / 8.0f;
            constexpr float CORNERS[4][2] = {{0, 0}, {1, 0}, {1, 1}, {0, 1}};
            for (const auto &corner : CORNERS) {
                glyph.x = x0 + corner[0] * side;
                glyph.y = y0 + corner[1] * side;
                glyph.s = s0 + corner[0] / 8.0f;
                glyph.t = t0 + corner[1] / 8.0f;
                glyphs.push_back(glyph);
            }
        }
        x += (art::LetterWidth(*c) + GAP) * unit;
    }
}

void SetMap(const uint8_t *dots)
{
    if (pictures.map == 0)
        glGenTextures(1, &pictures.map);
    glBindTexture(GL_TEXTURE_2D, pictures.map);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_ALPHA, 32, 32, 0, GL_ALPHA, GL_UNSIGNED_BYTE, dots);
}

void Map(float x, float y, float cell, Vector3 colour, float alpha)
{
    Flush();
    BeginText();
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    Unit(0, pictures.map);
    glColor4f(colour.x, colour.y, colour.z, alpha);
    glBegin(GL_QUADS);
    const float corners[4][2] = {{0, 0}, {1, 0}, {1, 1}, {0, 1}};
    for (const auto &corner : corners) {
        glTexCoord2f(corner[0], corner[1]);
        glVertex2f(x + corner[0] * 32 * cell, y + corner[1] * 32 * cell);
    }
    glEnd();
    Unit(0, 0);
    EndText();
}

void Boxes(const Box *boxes, int count)
{
    for (int i = 0; i < count; i++) {
        const Box &box = boxes[i];
        const Flat corner = MakeFlat(box.x0, box.y0, box.colour, box.alpha, box.alpha);
        const float places[4][2] = {{box.x0, box.y0}, {box.x1, box.y0}, {box.x1, box.y1}, {box.x0, box.y1}};
        for (const auto &place : places) {
            flats.push_back(corner);
            flats.back().x = place[0];
            flats.back().y = place[1];
        }
    }
}

void Bar(float x0, float y0, float x1, float y1, Vector3 colour, float alpha)
{
    Flush();  // it goes over everything that is there
    const Box box{x0, y0, x1, y1, colour, alpha};
    Boxes(&box, 1);
}

namespace {

// Lines have a soft edge and a glow. Across one there are six places: nothing, the glow, the line itself, and the same again.
constexpr float GLOW = 7;

struct Across6 {
    Across6(float wide, Vector3 colour, Vector3 ink, float alpha)
        : away{-wide * 0.5f - GLOW, -wide * 0.5f - 0.8f, -wide * 0.5f, wide * 0.5f, wide * 0.5f + 0.8f, wide * 0.5f + GLOW}
    {
        for (int i = 0; i < 6; i++) {
            bool line = i == 2 || i == 3, glow = i == 1 || i == 4;
            colours[i] = line ? MakeFlat(0, 0, ink, alpha, alpha) : MakeFlat(0, 0, colour, glow ? alpha * 0.28f : 0.0f, 0);
        }
    }
    float away[6];
    Flat colours[6];
};

// From one end to the other: each is a place, and the direction in which `away` is counted.
void Strip(const Across6 &across, const float (&from)[4], const float (&to)[4])
{
    for (int band = 0; band < 5; band++) {
        const int places[4] = {band, band + 1, band + 1, band};
        for (int i = 0; i < 4; i++) {
            const float(&end)[4] = i < 2 ? from : to;
            Flat corner = across.colours[places[i]];
            corner.x = end[0] + end[2] * across.away[places[i]];
            corner.y = end[1] + end[3] * across.away[places[i]];
            flats.push_back(corner);
        }
    }
}

}  // namespace

void Line(float x0, float y0, float x1, float y1, float wide, Vector3 colour, float alpha)
{
    float length = std::hypot(x1 - x0, y1 - y0) + 1e-6f;
    float nx = -(y1 - y0) / length, ny = (x1 - x0) / length;
    Strip(Across6(wide, colour, colour * 0.7f + Vector3{0.3f, 0.3f, 0.3f}, alpha), {x0, y0, nx, ny}, {x1, y1, nx, ny});
}

void Arc(float x, float y, float radius, float wide, float until, Vector3 colour, float alpha)
{
    constexpr int PARTS = 48;
    static float around[PARTS + 1][2];
    if (around[0][1] == 0) {
        for (int i = 0; i <= PARTS; i++) {
            float angle = TURN * static_cast<float>(i) / PARTS;
            around[i][0] = std::sin(angle);
            around[i][1] = -std::cos(angle);
        }
    }
    const Across6 across(wide, colour, colour, alpha);
    auto end = [&](float dx, float dy) { return std::array<float, 4>{x + dx * radius, y + dy * radius, dx, dy}; };
    until = std::clamp(until, 0.0f, 1.0f);
    const float parts = until * PARTS;
    for (int i = 0; static_cast<float>(i) < parts; i++) {
        auto from = end(around[i][0], around[i][1]);
        bool last = static_cast<float>(i + 1) > parts;
        auto to = last ? end(std::sin(until * TURN), -std::cos(until * TURN)) : end(around[i + 1][0], around[i + 1][1]);
        Strip(across, {from[0], from[1], from[2], from[3]}, {to[0], to[1], to[2], to[3]});
    }
}

void Glass(float x0, float y0, float x1, float y1, Vector3 colour, float alpha)
{
    constexpr float CUT = 16;  // two of its corners are cut off
    const float corners[6][2] = {{x0, y0}, {x1 - CUT, y0}, {x1, y0 + CUT}, {x1, y1}, {x0 + CUT, y1}, {x0, y1 - CUT}};
    for (int i : {0, 1, 2, 3, 0, 3, 4, 5}) {
        // a little light falls on it from above
        float down = (corners[i][1] - y0) / (y1 - y0), dark = alpha * (0.74f + 0.10f * down);
        Vector3 shade{colour.x * 0.11f * (1.0f - down), colour.y * (0.13f - 0.09f * down), colour.z * 0.11f * (1.0f - down) + 0.02f};
        flats.push_back(MakeFlat(corners[i][0], corners[i][1], shade, dark, dark));
    }
    for (int i = 0; i < 6; i++) {
        const float *from = corners[i], *to = corners[(i + 1) % 6];
        // bright above and at the cut, and nearly nothing below
        Line(from[0], from[1], to[0], to[1], 1.2f, colour, alpha * (i < 2 ? 0.75f : 0.30f));
    }
}

void Fruit(float x, float y, float size, float turn)
{
    Flush();
    // it is in front of everything, but it has a front and a back itself
    auto left = static_cast<GLint>((x - size) / Across() * static_cast<float>(width)), bottom = static_cast<GLint>((720.0f - y - size) / 720.0f * static_cast<float>(height));
    auto side = static_cast<GLsizei>(size * 2.0f / 720.0f * static_cast<float>(height));
    glEnable(GL_SCISSOR_TEST);
    glScissor(left, bottom, side, side);
    glClear(GL_DEPTH_BUFFER_BIT);
    glDisable(GL_SCISSOR_TEST);
    glMatrixMode(GL_PROJECTION);
    glLoadIdentity();
    glOrtho(0, Across(), 720, 0, -200, 200);
    glMatrixMode(GL_MODELVIEW);
    glLoadIdentity();
    const GLfloat from[4] = {-0.45f, -0.75f, 0.62f, 0}, light[4] = {1.15f, 1.10f, 1.05f, 1}, around[4] = {0.50f, 0.44f, 0.46f, 1};
    const GLfloat white[4] = {1, 1, 1, 1}, shine[4] = {0.75f, 0.75f, 0.70f, 1}, dull[4] = {0.05f, 0.05f, 0.05f, 1}, black[4] = {0, 0, 0, 1};
    glLightfv(GL_LIGHT0, GL_POSITION, from);
    glLightfv(GL_LIGHT0, GL_DIFFUSE, light);
    glLightfv(GL_LIGHT0, GL_SPECULAR, white);
    glLightfv(GL_LIGHT0, GL_AMBIENT, around);
    glLightModelfv(GL_LIGHT_MODEL_AMBIENT, black);
    glMaterialfv(GL_FRONT_AND_BACK, GL_AMBIENT_AND_DIFFUSE, white);
    glMaterialf(GL_FRONT_AND_BACK, GL_SHININESS, 42);
    Matrix4 model = xodk::math::MakeTranslation(Vector3{x, y, 0}) * xodk::math::MakeScaling(Vector3{size / 0.78f, -size / 0.78f, size / 0.78f}) *
                    xodk::math::MakeRotationX(0.42f) * xodk::math::MakeRotationY(turn);
    glLoadMatrixf(model.Data());
    glEnable(GL_NORMALIZE);
    glEnable(GL_LIGHTING);
    glEnable(GL_LIGHT0);
    glMaterialfv(GL_FRONT_AND_BACK, GL_SPECULAR, shine);
    glColor4f(1, 1, 1, 1);
    Unit(0, pictures.apple.colours);
    DrawFaces(appleShape, LIT);
    glMaterialfv(GL_FRONT_AND_BACK, GL_SPECULAR, dull);
    Unit(0, pictures.leaf.colours);
    glDisable(GL_CULL_FACE);
    DrawFaces(leafShape, LIT);
    glEnable(GL_CULL_FACE);
    Unit(0, 0);
    glDisable(GL_LIGHTING);
    glDisable(GL_LIGHT0);
    glDisable(GL_NORMALIZE);
    glMatrixMode(GL_PROJECTION);
    glLoadMatrixf(projection.Data());
    glMatrixMode(GL_MODELVIEW);
}

void Show()
{
    Flush();
    if (gl::EndFrame(statistics)) {
        GLenum error = glGetError();
        if (error != GL_NO_ERROR)
            std::printf("snake-byte: GL error 0x%04X\n", error);
    }
    SDL_GL_SwapWindow(window);
}

}  // namespace render
