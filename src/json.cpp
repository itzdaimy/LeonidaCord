#include "json.h"

#include <charconv>
#include <cmath>

namespace leonidacord {

class JsonReader {
public:
    explicit JsonReader(std::string_view text) : text_(text) {}

    std::optional<Json> document() {
        Json value;
        if (!read(value, 0)) {
            return std::nullopt;
        }
        skipSpace();
        return text_.empty() ? std::optional(std::move(value)) : std::nullopt;
    }

private:
    static constexpr int maxDepth = 8;

    void skipSpace() {
        const auto next = text_.find_first_not_of(" \t\r\n");
        text_.remove_prefix(next == std::string_view::npos ? text_.size() : next);
    }

    bool take(std::string_view token) {
        if (!text_.starts_with(token)) {
            return false;
        }
        text_.remove_prefix(token.size());
        return true;
    }

    bool takeSymbol(std::string_view symbol) {
        skipSpace();
        return take(symbol);
    }

    bool read(Json& out, int depth) {
        skipSpace();
        if (text_.empty() || depth > maxDepth) {
            return false;
        }
        switch (text_.front()) {
        case '{': return readObject(out, depth);
        case '[': return readArray(out, depth);
        case '"': return readString(out.value_.emplace<std::string>());
        case 't': out.value_ = true; return take("true");
        case 'f': out.value_ = false; return take("false");
        case 'n': out.value_ = nullptr; return take("null");
        default: return readNumber(out);
        }
    }

    bool readObject(Json& out, int depth) {
        auto& members = out.value_.emplace<Json::Object>();
        take("{");
        if (takeSymbol("}")) {
            return true;
        }
        do {
            std::string key;
            skipSpace();
            if (!readString(key) || !takeSymbol(":") || !read(members[key], depth + 1)) {
                return false;
            }
        } while (takeSymbol(","));
        return takeSymbol("}");
    }

    bool readArray(Json& out, int depth) {
        auto& items = out.value_.emplace<Json::Array>();
        take("[");
        if (takeSymbol("]")) {
            return true;
        }
        do {
            if (!read(items.emplace_back(), depth + 1)) {
                return false;
            }
        } while (takeSymbol(","));
        return takeSymbol("]");
    }

    bool readNumber(Json& out) {
        double number = 0.0;
        const auto [end, error] = std::from_chars(text_.data(), text_.data() + text_.size(), number);
        if (error != std::errc{} || !std::isfinite(number)) {
            return false;
        }
        text_.remove_prefix(end - text_.data());
        out.value_ = number;
        return true;
    }

    bool readHex(unsigned& unit) {
        if (text_.size() < 4) {
            return false;
        }
        const auto [end, error] = std::from_chars(text_.data(), text_.data() + 4, unit, 16);
        if (error != std::errc{} || end != text_.data() + 4) {
            return false;
        }
        text_.remove_prefix(4);
        return true;
    }

    bool readUnicode(std::string& out) {
        unsigned code = 0;
        if (!readHex(code)) {
            return false;
        }
        if (code >= 0xD800 && code < 0xDC00) {
            unsigned low = 0;
            if (!take("\\u") || !readHex(low) || low < 0xDC00 || low > 0xDFFF) {
                return false;
            }
            code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
        } else if (code >= 0xDC00 && code < 0xE000) {
            return false;
        }
        if (code < 0x80) {
            out += static_cast<char>(code);
        } else if (code < 0x800) {
            out += static_cast<char>(0xC0 | code >> 6);
            out += static_cast<char>(0x80 | (code & 0x3F));
        } else if (code < 0x10000) {
            out += static_cast<char>(0xE0 | code >> 12);
            out += static_cast<char>(0x80 | (code >> 6 & 0x3F));
            out += static_cast<char>(0x80 | (code & 0x3F));
        } else {
            out += static_cast<char>(0xF0 | code >> 18);
            out += static_cast<char>(0x80 | (code >> 12 & 0x3F));
            out += static_cast<char>(0x80 | (code >> 6 & 0x3F));
            out += static_cast<char>(0x80 | (code & 0x3F));
        }
        return true;
    }

    bool readString(std::string& out) {
        if (!take("\"")) {
            return false;
        }
        while (!text_.empty()) {
            const char next = text_.front();
            text_.remove_prefix(1);
            if (next == '"') {
                return true;
            }
            if (next != '\\') {
                out += next;
                continue;
            }
            if (text_.empty()) {
                return false;
            }
            const char escaped = text_.front();
            text_.remove_prefix(1);
            switch (escaped) {
            case '"':
            case '\\':
            case '/': out += escaped; break;
            case 'b': out += '\b'; break;
            case 'f': out += '\f'; break;
            case 'n': out += '\n'; break;
            case 'r': out += '\r'; break;
            case 't': out += '\t'; break;
            case 'u':
                if (!readUnicode(out)) {
                    return false;
                }
                break;
            default: return false;
            }
        }
        return false;
    }

    std::string_view text_;
};

std::optional<Json> Json::parse(std::string_view text) {
    return JsonReader(text).document();
}

const Json* Json::find(std::string_view key) const {
    const auto members = std::get_if<Object>(&value_);
    if (!members) {
        return nullptr;
    }
    const auto member = members->find(key);
    return member == members->end() ? nullptr : &member->second;
}

std::string_view Json::text(std::string_view key) const {
    const auto member = find(key);
    const auto value = member ? std::get_if<std::string>(&member->value_) : nullptr;
    return value ? std::string_view(*value) : std::string_view{};
}

std::optional<double> Json::asNumber() const {
    const auto value = std::get_if<double>(&value_);
    return value ? std::optional(*value) : std::nullopt;
}

std::optional<double> Json::number(std::string_view key) const {
    const auto member = find(key);
    return member ? member->asNumber() : std::nullopt;
}

const Json::Array* Json::array(std::string_view key) const {
    const auto member = find(key);
    return member ? member->asArray() : nullptr;
}

}
