#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include "mod_events.h"

#include <leonidacord.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <format>

namespace leonidacord {
namespace {

constexpr std::size_t maxMods = 32;
constexpr std::size_t maxAreaPoints = 128;
constexpr double maxCoordinate = 20000.0;
constexpr double maxTtlSeconds = 300.0;
constexpr double defaultTtlSeconds = 60.0;

constexpr std::array<std::string_view, static_cast<unsigned>(GameplayState::Count)> stateNames{
    "unknown", "on_foot", "walking", "running", "driving", "passenger", "swimming", "motorcycling",
    "cycling", "boating", "flying", "grounded_aircraft", "loading", "cutscene", "skydiving", "diving",
    "climbing", "sprinting", "incapacitated", "fighting", "on_phone", "indoors",
};

bool validId(std::string_view id) {
    return !id.empty() && id.size() <= 32 && std::ranges::all_of(id, [](char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') ||
               c == '-' || c == '_' || c == '.';
    });
}

std::optional<Json> readPayload(vise_str_view_t payload) {
    const std::string_view text(payload.data, payload.data ? payload.len : 0);
    if (text.empty() || MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.data(),
                                            static_cast<int>(text.size()), nullptr, 0) <= 0) {
        return std::nullopt;
    }
    return Json::parse(text);
}

std::string cleanText(std::string_view text) {
    std::string clean;
    for (const char c : text) {
        const bool blank = static_cast<unsigned char>(c) <= 0x20 || c == 0x7F;
        if (!blank) {
            clean += c;
        } else if (!clean.empty() && clean.back() != ' ') {
            clean += ' ';
        }
    }
    if (clean.ends_with(' ')) {
        clean.pop_back();
    }
    return clean;
}

bool validCoordinate(std::optional<double> value) {
    return value && std::abs(*value) <= maxCoordinate;
}

}

void ModEvents::start(vise::Host host) {
    host_ = host;
    if (host_.subscribe_event(sdk::presenceEvent, onPresence, this, &presenceHandle_) != VISE_OK) {
        presenceHandle_ = {};
    }
    if (host_.subscribe_event(sdk::areaEvent, onArea, this, &areaHandle_) != VISE_OK) {
        areaHandle_ = {};
    }
}

void ModEvents::stop() {
    for (auto* handle : {&presenceHandle_, &areaHandle_}) {
        if (handle->id != 0) {
            host_.unsubscribe_event(*handle);
            *handle = {};
        }
    }
    entries_.clear();
    shared_.clear();
}

void ModEvents::announce() {
    host_.emit_event(sdk::readyEvent, std::format(R"({{"version":{}}})", sdk::version),
                     VISE_EVENT_EMIT_DEFERRED | VISE_EVENT_EMIT_EXCLUDE_SELF);
}

void ModEvents::share(const GameplayActivity& activity) {
    const auto character = activity.character == Character::Jason ? "jason"
        : activity.character == Character::Lucia ? "lucia" : "";
    auto payload = std::format(
        R"({{"state":"{}","area":{},"city":{},"county":{},"character":"{}","wanted":{}}})",
        stateNames[static_cast<unsigned>(activity.state)], sdk::quote(activity.place.area.name.view()),
        sdk::quote(activity.place.city.name.view()), sdk::quote(activity.place.county.name.view()),
        character, activity.wantedStars);
    if (payload != shared_) {
        shared_ = std::move(payload);
        host_.emit_event(sdk::activityEvent, shared_, VISE_EVENT_EMIT_DEFERRED | VISE_EVENT_EMIT_EXCLUDE_SELF);
    }
}

ModText ModEvents::current(ULONGLONG now) {
    std::erase_if(entries_, [now](const auto& entry) { return entry.second.expires <= now; });
    const auto best = std::ranges::max_element(entries_, {}, [](const auto& entry) {
        return std::pair(entry.second.priority, entry.second.updated);
    });
    return best == entries_.end() ? ModText{} : best->second.text;
}

void VISE_CALL ModEvents::onPresence(void* user, vise_str_view_t, vise_str_view_t payload) {
    try {
        static_cast<ModEvents*>(user)->updatePresence(readPayload(payload));
    } catch (...) {
    }
}

void VISE_CALL ModEvents::onArea(void* user, vise_str_view_t, vise_str_view_t payload) {
    try {
        static_cast<ModEvents*>(user)->updateArea(readPayload(payload));
    } catch (...) {
    }
}

void ModEvents::updatePresence(const std::optional<Json>& request) {
    const auto id = request ? request->text("id") : std::string_view{};
    if (!validId(id)) {
        return;
    }

    ModText text;
    text.id = id;
    text.activity = cleanText(request->text("activity"));
    text.location = cleanText(request->text("location"));
    text.details = cleanText(request->text("details"));
    text.state = cleanText(request->text("state"));
    const auto existing = entries_.find(id);
    if (text.activity.empty() && text.location.empty() && text.details.empty() && text.state.empty()) {
        if (existing != entries_.end()) {
            entries_.erase(existing);
        }
        return;
    }
    if (existing == entries_.end() && entries_.size() >= maxMods) {
        return;
    }

    const auto now = GetTickCount64();
    const auto ttl = std::clamp(request->number("ttl").value_or(defaultTtlSeconds), 1.0, maxTtlSeconds);
    const auto priority = std::clamp(request->number("priority").value_or(0.0), -100.0, 100.0);
    entries_.insert_or_assign(std::string(id), Entry{
        text, static_cast<int>(priority), now, now + static_cast<ULONGLONG>(ttl * 1000.0)
    });
}

void ModEvents::updateArea(const std::optional<Json>& request) {
    const auto id = request ? request->text("id") : std::string_view{};
    if (!validId(id)) {
        return;
    }
    const auto name = cleanText(request->text("name"));
    if (name.empty()) {
        areas_.remove(id);
        return;
    }

    auto prefix = cleanText(request->text("prefix"));
    CustomArea area{.label = {name, prefix.empty() ? "in" : std::move(prefix)}};
    if (const auto points = request->array("points")) {
        if (points->size() > maxAreaPoints) {
            return;
        }
        for (const auto& point : *points) {
            const auto pair = point.asArray();
            if (!pair || pair->size() < 2 || !validCoordinate((*pair)[0].asNumber()) ||
                !validCoordinate((*pair)[1].asNumber())) {
                return;
            }
            area.points.emplace_back(static_cast<float>(*(*pair)[0].asNumber()),
                                     static_cast<float>(*(*pair)[1].asNumber()));
        }
    }
    const auto radius = request->number("radius");
    if (area.points.size() == 1 && validCoordinate(radius) && *radius > 0.0) {
        area.radius = static_cast<float>(*radius);
    } else if (area.points.size() < 3) {
        return;
    }
    areas_.add(id, std::move(area));
}

}
