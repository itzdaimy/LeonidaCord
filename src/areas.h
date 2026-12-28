#pragma once

#include <cstdint>
#include <map>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

namespace leonidacord {

enum class AreaKind { Neighborhood, City, County, Water };

struct AreaPoint {
    std::int16_t x;
    std::int16_t y;
};

struct AreaShape {
    std::string_view name;
    std::string_view prefix;
    AreaKind kind;
    std::uint16_t first;
    std::uint16_t count;
};

struct AreaLabel {
    std::string name;
    std::string prefix;
    bool operator==(const AreaLabel&) const = default;
};

struct Location {
    AreaLabel custom;
    AreaLabel neighborhood;
    AreaLabel city;
    AreaLabel county;
    AreaLabel water;
    bool operator==(const Location&) const = default;
};

struct CustomArea {
    AreaLabel label;
    std::vector<std::pair<float, float>> points;
    float radius = 0.0f;
};

class AreaMap {
public:
    Location find(float x, float y, bool useCustom) const;
    bool add(std::string_view id, CustomArea area);
    void remove(std::string_view id);

private:
    std::map<std::string, CustomArea, std::less<>> custom_;
};

}
