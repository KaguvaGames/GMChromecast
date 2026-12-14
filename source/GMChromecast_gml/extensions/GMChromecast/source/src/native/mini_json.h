// Reads the flat JSON objects that GMChromecast_Tools writes: { "name": string | number | bool, ... }. Nothing else.
#pragma once
#include <string>
#include <string_view>

std::string json_quote(std::string_view text);
bool json_get_string(std::string_view object, std::string_view key, std::string& out);
bool json_get_number(std::string_view object, std::string_view key, double& out);
bool json_get_bool(std::string_view object, std::string_view key, bool& out);
