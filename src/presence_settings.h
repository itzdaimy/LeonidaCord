#pragma once

#include <cstdint>
#include <iosfwd>
#include <filesystem>
#include <string>
#include <string_view>

#include "gameplay_activity.h"

#include <array>
#include <map>

namespace leonidacord {

inline constexpr std::uint64_t leonidaCordAppId = 1580938487501168728;

enum class ConsoleArtwork { Xbox, Ps5 };
enum class LocationDetail { Area, City, County };
enum class SmallIcon { Off, Auto, Character, Wanted };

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
    bool showMods;
    LocationDetail locationDetail;
    SmallIcon smallIcon;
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
    std::map<std::string, std::string, std::less<>> placeNames;
};

struct DiscordCard {
    std::uint64_t applicationId;
    std::string_view artwork;
    bool operator==(const DiscordCard&) const = default;
};

struct GameplayText {
    std::string details;
    std::string state;
    std::string icon;
    std::string iconText;
    bool operator==(const GameplayText&) const = default;
};

PresenceSettings readPresenceSettings(const std::filesystem::path& path, std::ostream& warnings);
DiscordCard selectDiscordCard(const PresenceSettings& settings, bool useGameProfile);
GameplayText formatGameplay(const GameplayActivity& activity, const PresenceSettings& settings);

} 
