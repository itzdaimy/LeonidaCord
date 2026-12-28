#include "areas.h"
#include "area_data.h"

#include <cmath>
#include <numbers>
#include <span>

namespace leonidacord {
namespace {

constexpr std::size_t maxCustomAreas = 64;

template <typename Point>
bool contains(std::span<const Point> points, float x, float y) {
    bool inside = false;
    auto [previousX, previousY] = points.back();
    for (const auto [pointX, pointY] : points) {
        if ((pointY > y) != (previousY > y) &&
            x < static_cast<float>(previousX - pointX) * (y - pointY) / static_cast<float>(previousY - pointY) + pointX) {
            inside = !inside;
        }
        previousX = pointX;
        previousY = pointY;
    }
    return inside;
}

bool contains(const CustomArea& area, float x, float y) {
    if (area.points.size() == 1) {
        return std::hypot(x - area.points[0].first, y - area.points[0].second) <= area.radius;
    }
    return contains(std::span<const std::pair<float, float>>(area.points), x, y);
}

float size(const CustomArea& area) {
    if (area.points.size() == 1) {
        return area.radius * area.radius * std::numbers::pi_v<float>;
    }
    float doubled = 0.0f;
    auto [previousX, previousY] = area.points.back();
    for (const auto [x, y] : area.points) {
        doubled += previousX * y - x * previousY;
        previousX = x;
        previousY = y;
    }
    return std::abs(doubled) / 2.0f;
}

}

Location AreaMap::find(float x, float y, bool useCustom) const {
    Location location;
    const auto labelFor = [&](AreaKind kind) -> AreaLabel& {
        switch (kind) {
        case AreaKind::Neighborhood: return location.neighborhood;
        case AreaKind::City: return location.city;
        case AreaKind::County: return location.county;
        default: return location.water;
        }
    };
    for (const auto& shape : areaShapes) {
        auto& label = labelFor(shape.kind);
        if (label.name.empty() && contains(std::span(areaPoints).subspan(shape.first, shape.count), x, y)) {
            label = {std::string(shape.name), std::string(shape.prefix)};
        }
    }

    const CustomArea* smallest = nullptr;
    if (useCustom) {
        for (const auto& [id, area] : custom_) {
            if (contains(area, x, y) && (!smallest || size(area) < size(*smallest))) {
                smallest = &area;
            }
        }
    }
    if (smallest) {
        location.custom = smallest->label;
    }
    return location;
}

bool AreaMap::add(std::string_view id, CustomArea area) {
    const auto existing = custom_.find(id);
    if (existing != custom_.end()) {
        existing->second = std::move(area);
        return true;
    }
    if (custom_.size() >= maxCustomAreas) {
        return false;
    }
    custom_.emplace(id, std::move(area));
    return true;
}

void AreaMap::remove(std::string_view id) {
    if (const auto existing = custom_.find(id); existing != custom_.end()) {
        custom_.erase(existing);
    }
}

}
