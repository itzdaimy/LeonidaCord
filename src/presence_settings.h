#pragma once

#include <cstdint>
#include <iosfwd>
#include <filesystem>
#include <string>
#include <string_view>

#include "gameplay_activity.h"

#include <array>

namespace leonidacord {

inline constexpr std::uint64_t leonidaCordAppId = 1580938487501168728;

enum class ConsoleArtwork { Xbox, Ps5 };

struct PresenceSettings {
    std::string artworkKey;
    bool gameProfile;
    ConsoleArtwork consoleArtwork;
    bool timer;
    bool gameplayText;
    bool showLocation;
    bool showWanted;
    bool showCharacter;
    bool showSpeed;
    bool metricSpeed;
    int speedMinimum;
    int speedStep;
    std::string detailsFormat;
    std::string stateFormat;
    std::string contextSeparator;
    std::string speedFormat;
    std::string cruisingLabel;
    std::string wantedLabel;
    std::string wantedSingularLabel;
    std::string characterLabel;
    std::array<std::string, static_cast<unsigned>(GameplayState::Count)> movementLabels;
    std::array<std::string, static_cast<unsigned>(Region::Count)> locations;
};

struct DiscordCard {
    std::uint64_t applicationId;
    std::string_view artwork;
};

struct GameplayText {
    std::string details;
    std::string state;
    bool operator==(const GameplayText&) const = default;
};

PresenceSettings readPresenceSettings(const std::filesystem::path& path, std::ostream& warnings);
DiscordCard selectDiscordCard(const PresenceSettings& settings, bool useGameProfile);
GameplayText formatGameplay(const GameplayActivity& activity, const PresenceSettings& settings);

} 
