// The best apple eaters. See scores.hpp.

#include "scores.hpp"

#include <algorithm>
#include <cstdio>
#include <cstring>
#include <string>
#include <xodk/console/saves.hpp>

namespace scores {

Table table;

namespace {

namespace saves = xodk::console::saves;

constexpr const char *NAMES[] = {"scores.txt", "scores.new"};
bool kept = false;
int good = 0;  // which of the two files has the latest list. The other one is written next

std::string Folder()
{
    std::string folder;
    saves::SaveResult result = saves::OpenSave("High scores", &folder);
    kept = result == saves::SaveResult::SUCCESS;
    if (!kept)
        std::printf("snake-byte: the hard disk: %s\n", saves::DescribeSaveResult(result));
    return folder;
}

uint32_t SumOf(const std::string &text)
{
    uint32_t sum = 1983;
    for (char letter : text)
        sum = (sum << 5 | sum >> 27) + static_cast<uint8_t>(letter);
    return sum;
}

std::string TextOf(const Table &what)
{
    char line[96];
    std::string text = "snake-byte 1\n";
    std::snprintf(line, sizeof line, "music %ld\nlast %s\n", static_cast<long>(what.music), what.last);
    text += line;
    for (const Place &place : what.places) {
        std::snprintf(line, sizeof line, "place %ld %ld %s\n", static_cast<long>(place.score), static_cast<long>(place.seconds), place.name);
        text += line;
    }
    return text;
}

// The rest of the line, with nothing in it that is not on our keyboard
void TakeName(char (&name)[NAME + 1], const char *from)
{
    int length = 0;
    for (; length < NAME && from[length] >= ' ' && from[length] <= '_'; length++)
        name[length] = from[length];
    name[length] = 0;
}

bool Read(const std::string &path)
{
    std::FILE *file = std::fopen(path.c_str(), "rb");
    if (file == nullptr)
        return false;
    std::string text(4096, 0);
    text.resize(std::fread(text.data(), 1, text.size(), file));
    std::fclose(file);
    // the last line is the sum of all others
    size_t end = text.rfind("sum ");
    unsigned long sum = 0;
    if (end == std::string::npos || std::sscanf(text.c_str() + end, "sum %lx", &sum) != 1 || sum != SumOf(text.substr(0, end)))
        return false;
    Table now{};
    int count = 0;
    for (size_t from = 0; from < end;) {
        size_t until = text.find('\n', from);
        std::string line = text.substr(from, until - from);
        long score = 0, seconds = 0, music = 0;
        int name = 0;
        if (std::sscanf(line.c_str(), "music %ld", &music) == 1)
            now.music = static_cast<int32_t>(music);
        else if (line.rfind("last ", 0) == 0)
            TakeName(now.last, line.c_str() + 5);
        else if (count < PLACES && std::sscanf(line.c_str(), "place %ld %ld%n", &score, &seconds, &name) == 2) {
            Place &place = now.places[count++];
            place.score = static_cast<int32_t>(score);
            place.seconds = static_cast<int32_t>(seconds);
            if (line[static_cast<size_t>(name)] == ' ')
                TakeName(place.name, line.c_str() + name + 1);
        }
        from = until + 1;
    }
    table = now;
    return true;
}

}  // namespace

void Load()
{
    table = {};
    std::string folder = Folder();
    if (!kept)
        return;
    for (int i = 0; i < 2; i++) {
        if (Read(folder + NAMES[i])) {
            good = i;
            std::printf("snake-byte: the best score is %ld\n", static_cast<long>(table.places[0].score));
            return;
        }
    }
    std::printf("snake-byte: a new list of high scores\n");
}

void Save()
{
    std::string folder = Folder();
    if (!kept)
        return;
    // the old list stays until all of the new one is there
    std::string text = TextOf(table), fresh = folder + NAMES[1 - good], old = folder + NAMES[good];
    char sum[24];
    std::snprintf(sum, sizeof sum, "sum %08lx\n", static_cast<unsigned long>(SumOf(text)));
    text += sum;
    std::FILE *file = std::fopen(fresh.c_str(), "wb");
    kept = file != nullptr && std::fwrite(text.data(), 1, text.size(), file) == text.size();
    if (file != nullptr)
        kept = std::fclose(file) == 0 && kept;
    if (kept) {
        std::remove(old.c_str());
        good = 1 - good;
        // the first of the names is the one that is looked for first
        if (good == 1 && std::rename(fresh.c_str(), old.c_str()) == 0)
            good = 0;
    }
    std::printf("snake-byte: the high scores are %s\n", kept ? "saved" : "not saved");
}

bool Kept()
{
    return kept;
}

int Enter(int32_t score, int32_t seconds)
{
    int at = PLACES;
    while (at > 0 && score >= table.places[at - 1].score)
        at--;
    if (at == PLACES || score <= 0)
        return -1;
    std::copy_backward(table.places + at, table.places + PLACES - 1, table.places + PLACES);
    table.places[at] = {};
    std::strcpy(table.places[at].name, table.last);
    table.places[at].score = score;
    table.places[at].seconds = seconds;
    return at;
}

}  // namespace scores
