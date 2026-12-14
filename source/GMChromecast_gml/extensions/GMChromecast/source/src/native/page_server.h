// The simulated TV's screen: serves one folder over HTTP and talks to the page in it over a WebSocket (/tv).
// It listens on 127.0.0.1 only, so nothing outside this computer can reach it, and answers only pages it served itself.
#pragma once
#include <atomic>
#include <functional>
#include <mutex>
#include <string>
#include <thread>

class PageServer {
public:
    // Both are called from the server's thread
    PageServer(std::function<void(bool)> on_page, std::function<void(const std::string&)> on_text);

    // Returns the port, or 0. port 0 = any free one. An open server is closed first.
    int open(int port, const std::string& folder);
    void close();
    // Text for the page; dropped when none is open
    void send(const std::string& text);

private:
    void run(std::intptr_t listener, std::string folder, int port, std::uint64_t epoch);

    std::function<void(bool)> on_page_;
    std::function<void(const std::string&)> on_text_;
    std::thread thread_;
    std::atomic<std::uint64_t> epoch_{0}; // a new number tells the running thread to end
    std::mutex mx_;
    std::string outgoing_; // WebSocket frames, guarded by mx_
    bool connected_ = false; // guarded by mx_
};
