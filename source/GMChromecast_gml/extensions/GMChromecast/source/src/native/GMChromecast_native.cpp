// GMChromecast on Windows, macOS and Linux. There is no Google Cast here: Google's SDK exists for Android, iOS and the web
// only, and its terms (3.4.2) rule out giving games a way to cast without it. What this file has is the screen of the
// simulated TV: a small web server for the receiver page, reachable from this computer only (it listens on 127.0.0.1).
#include "GMChromecast_native.h"
#include "page_server.h"
#include "mini_json.h"
#include <mutex>
#include <string>

using gm::wire::GMFunction;

namespace {

constexpr int kOk = 0, kNotSupported = -2, kInvalidArgument = -3, kSdkError = -100;

std::mutex g_mx;
GMFunction g_event; // guarded by g_mx

void emit(const std::string& json) {
    GMFunction cb;
    {
        std::lock_guard<std::mutex> lock(g_mx);
        cb = g_event;
    }
    if (cb) cb.call(json); // queued by ExtensionCore for the game thread
}

// Never destroyed: its thread may still be finishing while the game closes
PageServer& page() {
    static PageServer* p = new PageServer(
        [](bool on) { emit(std::string("{\"e\":\"page\",\"on\":") + (on ? "true}" : "false}")); },
        [](const std::string& text) { emit("{\"e\":\"page_text\",\"text\":" + json_quote(text) + "}"); });
    return *p;
}

} // namespace

std::string __chromecast_get_platform() { return "no Google Cast on this platform"; }

bool __chromecast_is_supported() { return false; }

std::int32_t __chromecast_start(std::string_view options, const GMFunction& on_event) {
    bool simulate = false;
    if (!json_get_bool(options, "simulate", simulate) || !simulate) return kNotSupported;
    std::lock_guard<std::mutex> lock(g_mx);
    g_event = on_event;
    return kOk;
}

std::int32_t __chromecast_command(double, std::string_view name, std::string_view data) {
    if (name == "page_open") {
        double port = 0;
        std::string folder;
        if (!json_get_number(data, "port", port) || !json_get_string(data, "folder", folder) || port < 0 || port > 65535) return kInvalidArgument;
        const int got = page().open(static_cast<int>(port), folder);
        return got > 0 ? got : kSdkError;
    }
    if (name == "page_close") {
        page().close();
        return kOk;
    }
    if (name == "page_text") {
        std::string text;
        if (!json_get_string(data, "text", text)) return kInvalidArgument;
        page().send(text);
        return kOk;
    }
    return kNotSupported;
}

std::int32_t __chromecast_stop() {
    page().close();
    std::lock_guard<std::mutex> lock(g_mx);
    g_event = GMFunction();
    return kOk;
}
