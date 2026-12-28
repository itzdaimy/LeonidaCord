#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include "presence_settings.h"

#include <charconv>
#include <cmath>
#include <fstream>
#include <initializer_list>
#include <iterator>
#include <map>
#include <string_view>
#include <utility>

namespace leonidacord {
namespace {

using Ini = std::map<std::string, std::string, std::less<>>;
using Replacement = std::pair<std::string_view, std::string_view>;

constexpr std::uint64_t gtaCatalogAppId = 1445160676522856458;
constexpr std::string_view ps5Artwork =
    "https://image.api.playstation.com/vulcan/ap/rnd/202606/1818/9f51f0ccdb65bd29c36a0907a738c2902a712f03e2fd6470.png";

constexpr std::string_view xboxArtwork =
    "https://cdn.discordapp.com/app-icons/1445160676522856458/251322eb2a778edc62ecce8d791e3701.png?size=512";
constexpr std::string_view iconFolder =
    "https://raw.githubusercontent.com/itzdaimy/LeonidaCord/main/documentation/images/icons/";
constexpr std::string_view placePrefix = "place_";

constexpr std::array<Replacement, static_cast<unsigned>(GameplayState::Count)> movementDefaults{{
    {"", ""},
    {"label_on_foot", "On foot"},
    {"label_walking", "Walking"},
    {"label_running", "Running"},
    {"label_driving", "Driving"},
    {"label_passenger", "Riding as a passenger"},
    {"label_swimming", "Swimming"},
    {"label_motorcycling", "Riding a motorcycle"},
    {"label_cycling", "Cycling"},
    {"label_boating", "Boating"},
    {"label_flying", "Flying"},
    {"label_grounded_aircraft", "In an aircraft"},
    {"label_loading", "Loading"},
    {"label_cutscene", "In a cutscene"},
    {"label_skydiving", "Skydiving"},
    {"label_diving", "Diving underwater"},
    {"label_climbing", "Climbing"},
    {"label_sprinting", "Sprinting"},
    {"label_incapacitated", "Incapacitated"},
    {"label_fighting", "In combat"},
    {"label_on_phone", "On the phone"},
    {"label_indoors", "Inside a building"},
}};

constexpr std::array<Replacement, static_cast<unsigned>(Region::Count)> locationDefaults{{
    {"", ""},
    {"location_vice_city", "in Vice City"},
    {"location_vice_beach_keys", "near Vice Beach / the Keys"},
    {"location_south_coast", "on the South Coast"},
    {"location_port_gellhorn", "in Port Gellhorn"},
    {"location_highlands", "in the Leonida Highlands"},
}};

std::string_view trim(std::string_view text) {
    constexpr std::string_view whitespace = " \t\r";
    const auto first = text.find_first_not_of(whitespace);
    return first == std::string_view::npos ? std::string_view{}
        : text.substr(first, text.find_last_not_of(whitespace) - first + 1);
}

Ini readIni(const std::filesystem::path& path, std::ostream& warnings) {
    std::ifstream input(path, std::ios::binary);
    const std::string contents{std::istreambuf_iterator<char>(input), {}};
    if (contents.find('\0') != std::string::npos) {
        warnings << "Save leonidacord.ini as UTF-8. Using the default settings.\n";
        return {};
    }
    std::string_view remaining(contents);
    if (remaining.starts_with("\xEF\xBB\xBF")) {
        remaining.remove_prefix(3);
    }

    Ini entries;
    while (!remaining.empty()) {
        const auto newline = remaining.find_first_of("\r\n");
        auto line = remaining.substr(0, newline);
        remaining.remove_prefix(newline == std::string_view::npos ? remaining.size() : newline + 1);
        line = line.substr(0, line.find_first_of(";#"));
        const auto separator = line.find('=');
        if (separator != std::string_view::npos) {
            const auto key = trim(line.substr(0, separator));
            if (!key.empty()) {
                entries[std::string(key)] = trim(line.substr(separator + 1));
            }
        }
    }
    return entries;
}

bool validUtf8(std::string_view value) {
    return value.empty() || (value.find('\0') == std::string_view::npos &&
        MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
                            static_cast<int>(value.size()), nullptr, 0) > 0);
}

std::string substitute(std::string_view pattern, std::initializer_list<Replacement> replacements) {
    std::string result;
    for (auto open = pattern.find('{'); open != std::string_view::npos; open = pattern.find('{')) {
        const auto close = pattern.find('}', open + 1);
        if (close == std::string_view::npos) {
            break;
        }
        result += pattern.substr(0, open);
        const auto token = pattern.substr(open, close - open + 1);
        auto replacement = token;
        for (const auto& [key, value] : replacements) {
            if (token == key) {
                replacement = value;
                break;
            }
        }
        result += replacement;
        pattern.remove_prefix(close + 1);
    }
    result += pattern;
    return std::string(trim(result));
}

std::string placeKey(std::string_view name) {
    std::string key(placePrefix);
    for (const char c : name) {
        if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')) {
            key += c;
        } else if (c >= 'A' && c <= 'Z') {
            key += static_cast<char>(c - 'A' + 'a');
        } else if (c != '\'' && key.back() != '_') {
            key += '_';
        }
    }
    return key;
}

std::string nameOf(const PlaceName& place, const PresenceSettings& settings) {
    if (place.name.empty()) {
        return {};
    }
    const auto renamed = settings.placeNames.find(placeKey(place.name.view()));
    return renamed == settings.placeNames.end() ? std::string(place.name.view()) : renamed->second;
}

std::string describe(const Place& place, const PresenceSettings& settings) {
    const auto phrase = [](const PlaceName& part, std::string_view name) {
        return part.prefix.empty() ? std::string(name) : std::string(part.prefix.view()) + ' ' + std::string(name);
    };
    const auto city = settings.locationDetail == LocationDetail::County ? std::string{} : nameOf(place.city, settings);
    if (settings.locationDetail == LocationDetail::Area) {
        if (const auto area = nameOf(place.area, settings); !area.empty()) {
            const bool addCity = !place.standalone && !city.empty() && city != area;
            return phrase(place.area, area) + (addCity ? ", " + city : "");
        }
    }
    if (!city.empty()) {
        return phrase(place.city, city);
    }
    const auto county = nameOf(place.county, settings);
    return county.empty() ? std::string{} : phrase(place.county, county);
}

} 

PresenceSettings readPresenceSettings(const std::filesystem::path& path, std::ostream& warnings) {
    const auto entries = readIni(path, warnings);
    const auto invalid = [&](std::string_view key, std::string_view fallback) {
        warnings << "Invalid " << key << " in leonidacord.ini. Using " << fallback << ".\n";
    };
    const auto setting = [&](std::string_view key, std::string_view fallback) -> std::string_view {
        if (const auto found = entries.find(key); found != entries.end()) {
            if (validUtf8(found->second)) {
                return found->second;
            }
            invalid(key, "the default");
        }
        return fallback;
    };
    const auto toggle = [&](std::string_view key, bool fallback) {
        const auto defaultValue = fallback ? "on" : "off";
        const auto value = setting(key, defaultValue);
        if (value == "on" || value == "off") {
            return value == "on";
        }
        invalid(key, defaultValue);
        return fallback;
    };
    const auto number = [&](std::string_view key, int fallback, int low, int high) {
        const auto defaultValue = std::to_string(fallback);
        const auto value = setting(key, defaultValue);
        int parsed = 0;
        const auto end = value.data() + value.size();
        const auto [position, error] = std::from_chars(value.data(), end, parsed);
        if (error == std::errc{} && position == end && parsed >= low && parsed <= high) {
            return parsed;
        }
        invalid(key, defaultValue);
        return fallback;
    };

    auto image = setting("image", "cover");
    if (image != "cover" && image != "cover2" && image != "off") {
        invalid("image", "cover");
        image = "cover";
    }
    const auto console = setting("console", "xbox");
    const bool ps5 = console == "ps5" || console == "ps";
    if (console != "xbox" && !ps5) {
        invalid("console", "xbox");
    }
    const auto unit = setting("speed_unit", "mph");
    if (unit != "mph" && unit != "kmh") {
        invalid("speed_unit", "mph");
    }

    const auto detail = setting("location_detail", "area");
    if (detail != "area" && detail != "city" && detail != "county") {
        invalid("location_detail", "area");
    }
    const auto icon = setting("small_icon", "auto");
    if (icon != "auto" && icon != "character" && icon != "wanted" && icon != "off") {
        invalid("small_icon", "auto");
    }

    PresenceSettings settings{
        .artworkKey = std::string(image == "off" ? std::string_view{} : image),
        .gameProfile = toggle("game_profile", true),
        .consoleArtwork = ps5 ? ConsoleArtwork::Ps5 : ConsoleArtwork::Xbox,
        .timer = toggle("timer", true),
        .gameplayText = toggle("text", false),
        .showLocation = toggle("show_location", true),
        .showWanted = toggle("show_wanted", true),
        .showCharacter = toggle("show_character", true),
        .showSpeed = toggle("show_speed", true),
        .showMods = toggle("show_mods", true),
        .locationDetail = detail == "city" ? LocationDetail::City
            : detail == "county" ? LocationDetail::County : LocationDetail::Area,
        .smallIcon = icon == "off" ? SmallIcon::Off : icon == "character" ? SmallIcon::Character
            : icon == "wanted" ? SmallIcon::Wanted : SmallIcon::Auto,
        .metricSpeed = unit == "kmh",
        .speedMinimum = number("speed_min", 5, 0, 100),
        .speedStep = number("speed_step", 5, 1, 25),
        .detailsFormat = std::string(setting("details_format", "{activity}{location}")),
        .stateFormat = std::string(setting("state_format", "{context}")),
        .contextSeparator = std::string(setting("context_separator", "|")),
        .speedFormat = std::string(setting("speed_format", "{activity} at {speed} {unit}")),
        .cruisingLabel = std::string(setting("label_cruising", "Cruising")),
        .wantedLabel = std::string(setting("label_wanted", "Wanted {stars} stars")),
        .wantedSingularLabel = std::string(setting("label_wanted_one", "Wanted {stars} star")),
        .characterLabel = std::string(setting("label_character", "Playing as {character}")),
    };
    for (std::size_t i = 1; i < movementDefaults.size(); ++i) {
        const auto [key, value] = movementDefaults[i];
        settings.movementLabels[i] = setting(key, value);
    }
    for (std::size_t i = 1; i < locationDefaults.size(); ++i) {
        const auto [key, value] = locationDefaults[i];
        settings.locations[i] = setting(key, value);
    }
    for (auto entry = entries.lower_bound(placePrefix);
         entry != entries.end() && entry->first.starts_with(placePrefix); ++entry) {
        settings.placeNames[entry->first] = setting(entry->first, "");
    }
    return settings;
}

DiscordCard selectDiscordCard(const PresenceSettings& settings, bool useGameProfile) {
    if (useGameProfile) {
        const bool needsBackdrop = settings.gameplayText && settings.smallIcon != SmallIcon::Off;
        return {gtaCatalogAppId, settings.consoleArtwork == ConsoleArtwork::Ps5 ? ps5Artwork
            : needsBackdrop ? xboxArtwork : std::string_view{}};
    }
    return {leonidaCordAppId, settings.artworkKey};
}

GameplayText formatGameplay(const GameplayActivity& activity, const PresenceSettings& settings) {
    if (!settings.gameplayText) {
        return {};
    }
    const auto movement = static_cast<unsigned>(activity.state);
    const auto region = static_cast<unsigned>(activity.region);
    const bool transition = activity.state == GameplayState::Loading || activity.state == GameplayState::Cutscene ||
                            activity.state == GameplayState::Incapacitated;
    std::string label = movement < settings.movementLabels.size() ? settings.movementLabels[movement] : "";
    std::string location;
    std::string wanted;
    std::string character;
    std::string speed;
    std::string icon;
    std::string iconText;
    const auto mod = settings.showMods ? activity.mod : ModText{};
    const auto unit = settings.metricSpeed ? "km/h" : "mph";

    if (!transition) {
        if (settings.showSpeed && activity.speedTenths > 0) {
            const auto converted = (activity.speedTenths / 10.0) * (settings.metricSpeed ? 3.6 : 2.236936292);
            const auto rounded = std::lround(converted / settings.speedStep) * settings.speedStep;
            if (converted >= settings.speedMinimum && rounded > 0) {
                speed = std::to_string(rounded);
                if (!label.empty() && !settings.speedFormat.empty()) {
                    auto speedLabel = std::string_view(label);
                    if (activity.state == GameplayState::Driving && !settings.cruisingLabel.empty()) {
                        speedLabel = settings.cruisingLabel;
                    }
                    label = substitute(settings.speedFormat, {
                        {"{activity}", speedLabel}, {"{speed}", speed}, {"{unit}", unit}
                    });
                }
            }
        }
        if (settings.showLocation) {
            location = activity.place == Place{} && region < settings.locations.size()
                ? settings.locations[region] : describe(activity.place, settings);
            if (!mod.location.empty()) {
                location = mod.location.view();
            }
            if (!location.empty()) {
                location.insert(0, 1, ' ');
            }
        }
        if (settings.showWanted && activity.wantedStars > 0 && activity.wantedStars <= 6) {
            const auto stars = std::to_string(activity.wantedStars);
            const auto& pattern = activity.wantedStars == 1 ? settings.wantedSingularLabel : settings.wantedLabel;
            wanted = substitute(pattern, {{"{stars}", stars}});
            if (settings.smallIcon == SmallIcon::Auto || settings.smallIcon == SmallIcon::Wanted) {
                icon = "wanted-" + stars;
                iconText = wanted;
            }
        }
        if (settings.showCharacter) {
            const auto identity = activity.character == Character::Jason ? "Jason"
                : activity.character == Character::Lucia ? "Lucia" : "";
            if (*identity) {
                character = substitute(settings.characterLabel, {{"{character}", identity}});
                if (icon.empty() && (settings.smallIcon == SmallIcon::Auto ||
                                     settings.smallIcon == SmallIcon::Character)) {
                    icon = activity.character == Character::Jason ? "jason" : "lucia";
                    iconText = identity;
                }
            }
        }
    }

    if (!mod.activity.empty()) {
        label = mod.activity.view();
    }
    if (mod.details.empty() && mod.state.empty() && label.empty() && location.empty() && wanted.empty() && character.empty() && speed.empty()) {
        return {};
    }
    std::string context = wanted;
    if (!character.empty()) {
        if (!context.empty()) {
            context += settings.contextSeparator.empty() ? " " : " " + settings.contextSeparator + " ";
        }
        context += character;
    }
    const auto placeToken = [&](const PlaceName& place) {
        return transition || !settings.showLocation ? std::string{} : nameOf(place, settings);
    };
    const auto area = placeToken(activity.place.area);
    const auto city = placeToken(activity.place.city);
    const auto county = placeToken(activity.place.county);
    const auto render = [&](std::string_view format) {
        return substitute(format, {{"{activity}", label}, {"{location}", location}, {"{wanted}", wanted},
                                   {"{area}", area}, {"{city}", city}, {"{county}", county},
                                   {"{character}", character}, {"{context}", context}, {"{speed}", speed},
                                   {"{unit}", speed.empty() ? "" : unit}});
    };
    GameplayText text{render(settings.detailsFormat), render(settings.stateFormat)};
    if (!mod.details.empty()) {
        text.details = mod.details.view();
    }
    if (!mod.state.empty()) {
        text.state = mod.state.view();
    }
    if (!icon.empty()) {
        text.icon = std::string(iconFolder) + icon + ".png";
        text.iconText = std::move(iconText);
    }
    return text;
}

} 
