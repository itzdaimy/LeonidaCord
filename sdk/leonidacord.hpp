#pragma once

#include <vise.hpp>

#include <format>
#include <string>
#include <string_view>
#include <vector>

namespace leonidacord::sdk {

inline constexpr int version = 1;
inline constexpr std::string_view presenceEvent = "leonidacord:presence";
inline constexpr std::string_view areaEvent = "leonidacord:area";
inline constexpr std::string_view readyEvent = "leonidacord:ready";
inline constexpr std::string_view activityEvent = "leonidacord:activity";

struct Presence {
    std::string_view id;
    std::string_view activity;
    std::string_view location;
    std::string_view details;
    std::string_view state;
    int priority = 0;
    int ttlSeconds = 60;
};

struct Point {
    float x;
    float y;
};

struct Area {
    std::string_view id;
    std::string_view name;
    std::string_view prefix = "in";
    std::vector<Point> points;
    float radius = 0.0f;
};

inline std::string quote(std::string_view text) {
    std::string quoted = "\"";
    for (const char c : text) {
        if (c == '"' || c == '\\') {
            quoted += '\\';
            quoted += c;
        } else if (static_cast<unsigned char>(c) < 0x20) {
            quoted += std::format("\\u{:04x}", static_cast<unsigned>(c));
        } else {
            quoted += c;
        }
    }
    return quoted + '"';
}

inline vise_status_t setPresence(const vise::Host& host, const Presence& presence) {
    return host.emit_event(presenceEvent, std::format(
        R"({{"id":{},"activity":{},"location":{},"details":{},"state":{},"priority":{},"ttl":{}}})",
        quote(presence.id), quote(presence.activity), quote(presence.location), quote(presence.details),
        quote(presence.state), presence.priority, presence.ttlSeconds));
}

inline vise_status_t clearPresence(const vise::Host& host, std::string_view id) {
    return host.emit_event(presenceEvent, std::format(R"({{"id":{}}})", quote(id)));
}

inline vise_status_t setArea(const vise::Host& host, const Area& area) {
    std::string points;
    for (const auto [x, y] : area.points) {
        points += std::format("{}[{},{}]", points.empty() ? "" : ",", x, y);
    }
    return host.emit_event(areaEvent, std::format(
        R"({{"id":{},"name":{},"prefix":{},"points":[{}],"radius":{}}})",
        quote(area.id), quote(area.name), quote(area.prefix), points, area.radius));
}

inline vise_status_t removeArea(const vise::Host& host, std::string_view id) {
    return host.emit_event(areaEvent, std::format(R"({{"id":{}}})", quote(id)));
}

}
