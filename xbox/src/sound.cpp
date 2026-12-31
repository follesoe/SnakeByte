// What there is to hear. See sound.hpp.

#include "sound.hpp"

#include <SDL3/SDL.h>
#include <algorithm>
#include <atomic>
#include <cstdint>
#include <cstdio>
#include <vector>
#include <xodk/audio/apu.hpp>
#include <xodk/audio/effects.hpp>
#include <xodk/audio/voice_pool.hpp>

namespace sound {

namespace {

namespace apu = xodk::audio::apu;

// --- The effects

constexpr int RATE = 22050;

std::vector<int16_t> samples[EFFECTS];
apu::VoicePool *pool = nullptr;

bool LoadEffects()
{
    std::FILE *file = std::fopen("D:\\sounds\\effects.pcm", "rb");
    if (file == nullptr)
        return false;
    uint32_t sizes[EFFECTS] = {};
    bool good = std::fread(sizes, sizeof(uint32_t), EFFECTS, file) == EFFECTS;
    for (int i = 0; i < EFFECTS && good; i++) {
        samples[i].resize(std::min(sizes[i], 10u * RATE));
        good = std::fread(samples[i].data(), sizeof(int16_t), samples[i].size(), file) == samples[i].size();
    }
    std::fclose(file);
    return good;
}

// --- The music: a thread that keeps a second of it ready

constexpr const char *FILES[TUNES] = {nullptr, "D:\\sounds\\moonlight.pcm", "D:\\sounds\\king.pcm", "D:\\sounds\\slither.pcm",
                                      "D:\\sounds\\fugue.pcm", "D:\\sounds\\storm.pcm", "D:\\sounds\\newworld.pcm"};
constexpr int MUSIC_RATE = 48000;  // what the sound chip runs at, so that nobody has to work it out again
constexpr int FRAME = 4;           // bytes: 16 bits, left and right
SDL_AudioStream *stream = nullptr;
std::atomic<int> wanted{SILENCE};
std::atomic<float> loudness{1.0f};

int SDLCALL PlayMusic(void *)
{
    static uint8_t bytes[16384];
    std::FILE *file = nullptr;
    int playing = SILENCE;
    float gain = 0;
    for (;;) {
        constexpr float MOST = 0.8f, STEP = 0.05f;
        float target = playing == wanted ? MOST * loudness : 0.0f;
        gain = gain < target ? std::min(target, gain + STEP) : std::max(target, gain - STEP);
        SDL_SetAudioStreamGain(stream, gain);
        if (playing != wanted && (gain <= 0 || playing == SILENCE)) {
            if (file != nullptr)
                std::fclose(file);
            SDL_ClearAudioStream(stream);
            playing = wanted;
            file = FILES[playing] != nullptr ? std::fopen(FILES[playing], "rb") : nullptr;
            gain = MOST * loudness;
        }
        while (file != nullptr && SDL_GetAudioStreamQueued(stream) < MUSIC_RATE * FRAME) {
            size_t count = std::fread(bytes, 1, sizeof bytes, file);
            if (count < sizeof bytes)
                std::fseek(file, 0, SEEK_SET);
            if (count == 0)
                break;
            SDL_PutAudioStreamData(stream, bytes, static_cast<int>(count));
        }
        SDL_Delay(25);
    }
}

}  // namespace

bool Start()
{
    bool loaded = LoadEffects();
    if (loaded && apu::Initialize() == apu::Result::SUCCESS) {
        pool = apu::CreateVoicePool(12, apu::WhenPoolFull::STOP_OLDEST);
        if (apu::SetReverbPreset(apu::ReverbPreset::STONE_CORRIDOR) != apu::Result::SUCCESS)
            std::printf("snake-byte: no reverb\n");
    }
    const SDL_AudioSpec spec{SDL_AUDIO_S16LE, 2, MUSIC_RATE};
    if (SDL_InitSubSystem(SDL_INIT_AUDIO))
        stream = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, nullptr, nullptr);
    if (stream != nullptr) {
        SDL_ResumeAudioStreamDevice(stream);
        SDL_DetachThread(SDL_CreateThread(PlayMusic, "music", nullptr));
    }
    return pool != nullptr && stream != nullptr;
}

void Play(Effect effect, float pitch)
{
    if (pool == nullptr)
        return;
    const std::vector<int16_t> &sound = samples[effect];
    const apu::Sound what{{sound.data(), static_cast<uint32_t>(sound.size() * sizeof(int16_t))}, {RATE, 1, 2, apu::Codec::PCM, apu::VoiceType::STATIC_2D}};
    apu::PlayParameters how;
    how.pitch = pitch;
    how.gain = 0.9f;
    how.reverbSend = effect == TICK ? 0.1f : 0.35f;
    static bool told = false;
    if (apu::PlaySound(pool, what, how) != apu::Result::SUCCESS && !told) {
        told = true;
        std::printf("snake-byte: a sound did not play\n");
    }
}

void Music(Tune tune)
{
    wanted = tune;
}

void SetLoudness(float now)
{
    loudness = now;
}

}  // namespace sound
