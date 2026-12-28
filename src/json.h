#pragma once

#include <map>
#include <optional>
#include <string>
#include <string_view>
#include <variant>
#include <vector>

namespace leonidacord {

class Json {
public:
    using Array = std::vector<Json>;
    using Object = std::map<std::string, Json, std::less<>>;

    static std::optional<Json> parse(std::string_view text);

    std::string_view text(std::string_view key) const;
    std::optional<double> number(std::string_view key) const;
    const Array* array(std::string_view key) const;
    const Array* asArray() const { return std::get_if<Array>(&value_); }
    std::optional<double> asNumber() const;
    bool isObject() const { return std::holds_alternative<Object>(value_); }

private:
    friend class JsonReader;

    const Json* find(std::string_view key) const;

    std::variant<std::nullptr_t, bool, double, std::string, Array, Object> value_;
};

}
