#include "mini_json.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>

namespace {

void put_utf8(std::string& out, std::uint32_t c) {
    if (c < 0x80) out += static_cast<char>(c);
    else if (c < 0x800) {
        out += static_cast<char>(0xC0 | (c >> 6));
        out += static_cast<char>(0x80 | (c & 63));
    } else if (c < 0x10000) {
        out += static_cast<char>(0xE0 | (c >> 12));
        out += static_cast<char>(0x80 | ((c >> 6) & 63));
        out += static_cast<char>(0x80 | (c & 63));
    } else {
        out += static_cast<char>(0xF0 | (c >> 18));
        out += static_cast<char>(0x80 | ((c >> 12) & 63));
        out += static_cast<char>(0x80 | ((c >> 6) & 63));
        out += static_cast<char>(0x80 | (c & 63));
    }
}

struct Reader {
    std::string_view s;
    size_t p = 0;

    void space() {
        while (p < s.size() && (s[p] == ' ' || s[p] == '\t' || s[p] == '\n' || s[p] == '\r')) p++;
    }
    bool eat(char c) {
        space();
        if (p >= s.size() || s[p] != c) return false;
        p++;
        return true;
    }
    bool hex4(std::uint32_t& out) {
        if (p + 4 > s.size()) return false;
        out = 0;
        for (int i = 0; i < 4; i++) {
            const char c = s[p++];
            out <<= 4;
            if (c >= '0' && c <= '9') out |= static_cast<std::uint32_t>(c - '0');
            else if (c >= 'a' && c <= 'f') out |= static_cast<std::uint32_t>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') out |= static_cast<std::uint32_t>(c - 'A' + 10);
            else return false;
        }
        return true;
    }
    bool string(std::string& out) {
        out.clear();
        if (!eat('"')) return false;
        while (p < s.size()) {
            const char c = s[p++];
            if (c == '"') return true;
            if (c != '\\') {
                out += c;
                continue;
            }
            if (p >= s.size()) return false;
            switch (const char e = s[p++]; e) {
                case 'n': out += '\n'; break;
                case 't': out += '\t'; break;
                case 'r': out += '\r'; break;
                case 'b': out += '\b'; break;
                case 'f': out += '\f'; break;
                case 'u': {
                    std::uint32_t u = 0, low = 0;
                    if (!hex4(u)) return false;
                    if (u >= 0xD800 && u < 0xDC00 && p + 1 < s.size() && s[p] == '\\' && s[p + 1] == 'u') {
                        p += 2;
                        if (!hex4(low)) return false;
                        u = 0x10000 + ((u - 0xD800) << 10) + ((low - 0xDC00) & 0x3FF);
                    }
                    put_utf8(out, u);
                    break;
                }
                default: out += e; // " \ /
            }
        }
        return false;
    }
    // a number, true, false or null as text
    std::string_view word() {
        space();
        const size_t from = p;
        while (p < s.size() && s[p] != ',' && s[p] != '}' && s[p] != ' ' && s[p] != '\n' && s[p] != '\r' && s[p] != '\t') p++;
        return s.substr(from, p - from);
    }
};

bool find(std::string_view object, std::string_view key, bool want_string, std::string& out) {
    Reader r{object};
    if (!r.eat('{')) return false;
    std::string name, value;
    while (r.string(name)) {
        if (!r.eat(':')) return false;
        r.space();
        const bool is_string = r.p < object.size() && object[r.p] == '"';
        if (is_string) {
            if (!r.string(value)) return false;
        } else value = std::string(r.word());
        if (name == key) {
            if (is_string != want_string) return false;
            out = value;
            return true;
        }
        if (!r.eat(',')) return false;
    }
    return false;
}

} // namespace

std::string json_quote(std::string_view text) {
    std::string out = "\"";
    for (const char c : text) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (static_cast<unsigned char>(c) < 0x20) {
                    char b[8];
                    std::snprintf(b, sizeof b, "\\u%04x", static_cast<unsigned>(static_cast<unsigned char>(c)));
                    out += b;
                } else out += c;
        }
    }
    return out + "\"";
}

bool json_get_string(std::string_view object, std::string_view key, std::string& out) { return find(object, key, true, out); }

bool json_get_number(std::string_view object, std::string_view key, double& out) {
    std::string v;
    if (!find(object, key, false, v) || v.empty()) return false;
    char* end = nullptr;
    out = std::strtod(v.c_str(), &end);
    return end != v.c_str();
}

bool json_get_bool(std::string_view object, std::string_view key, bool& out) {
    std::string v;
    if (!find(object, key, false, v)) return false;
    out = v == "true" || v == "1" || v == "1.0";
    return out || v == "false" || v == "0" || v == "0.0";
}
