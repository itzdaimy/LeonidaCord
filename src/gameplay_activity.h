#pragma once

#include <windows.h>

#include <cwchar>

namespace leonidacord {

enum class Movement : unsigned { Unknown, OnFoot, Walking, Running, Driving, Passenger, Swimming };
enum class Region : unsigned { Unknown, ViceCity, ViceBeachOrKeys, SouthCoast, PortGellhorn, Highlands };

struct GameplayActivity {
    Movement movement = Movement::Unknown;
    Region region = Region::Unknown;

    bool operator==(const GameplayActivity&) const = default;
};

inline void gameplayMappingName(wchar_t (&name)[64], DWORD runnerPid) {
    std::swprintf(name, 64, L"Local\\LeonidaCord-Gameplay-v1-%lu", runnerPid);
}

inline LONG64 packGameplay(GameplayActivity activity, ULONGLONG sampledAt) {
    return static_cast<LONG64>((sampledAt << 8) | (static_cast<unsigned>(activity.region) << 4) |
                               static_cast<unsigned>(activity.movement));
}

inline GameplayActivity readGameplay(volatile LONG64* sample) {
    if (!sample) {
        return {};
    }
    const auto value = static_cast<ULONGLONG>(InterlockedCompareExchange64(sample, 0, 0));
    const auto sampledAt = value >> 8;
    if (!sampledAt || GetTickCount64() - sampledAt > 5000) {
        return {};
    }
    return {static_cast<Movement>(value & 0xF), static_cast<Region>((value >> 4) & 0xF)};
}

}  // namespace leonidacord
