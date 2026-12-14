#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
using Sock = SOCKET;
static void sock_close(Sock s) { closesocket(s); }
static void sock_nonblocking(Sock s) { u_long on = 1; ioctlsocket(s, FIONBIO, &on); }
static bool sock_would_block() { return WSAGetLastError() == WSAEWOULDBLOCK; }
static const Sock kBad = INVALID_SOCKET;
#define poll WSAPoll
#else
#include <arpa/inet.h>
#include <cerrno>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <sys/socket.h>
#include <unistd.h>
using Sock = int;
static void sock_close(Sock s) { ::close(s); }
static void sock_nonblocking(Sock s) { fcntl(s, F_SETFL, fcntl(s, F_GETFL, 0) | O_NONBLOCK); }
static bool sock_would_block() { return errno == EWOULDBLOCK || errno == EAGAIN; }
static const Sock kBad = -1;
#endif

#include "page_server.h"
#include <algorithm>
#include <array>
#include <cctype>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <vector>

namespace {

constexpr size_t kMaxRequest = 16 * 1024, kMaxFrame = 1024 * 1024, kMaxClients = 16, kMaxQueue = 8 * 1024 * 1024;

// SHA-1, only for the WebSocket handshake (RFC 6455)
std::array<std::uint8_t, 20> sha1(std::string m) {
    const auto rol = [](std::uint32_t v, int n) { return (v << n) | (v >> (32 - n)); };
    std::uint32_t h[5] = {0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0};
    const std::uint64_t bits = static_cast<std::uint64_t>(m.size()) * 8;
    m += static_cast<char>(0x80);
    while (m.size() % 64 != 56) m += '\0';
    for (int i = 7; i >= 0; i--) m += static_cast<char>((bits >> (i * 8)) & 255);
    for (size_t o = 0; o < m.size(); o += 64) {
        std::uint32_t w[80];
        for (size_t i = 0; i < 16; i++) {
            w[i] = 0;
            for (size_t k = 0; k < 4; k++) w[i] = (w[i] << 8) | static_cast<std::uint8_t>(m[o + i * 4 + k]);
        }
        for (int i = 16; i < 80; i++) w[i] = rol(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
        std::uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
        for (int i = 0; i < 80; i++) {
            std::uint32_t f, k;
            if (i < 20) { f = (b & c) | (~b & d); k = 0x5A827999; }
            else if (i < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1; }
            else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDC; }
            else { f = b ^ c ^ d; k = 0xCA62C1D6; }
            const std::uint32_t t = rol(a, 5) + f + e + k + w[i];
            e = d; d = c; c = rol(b, 30); b = a; a = t;
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e;
    }
    std::array<std::uint8_t, 20> out{};
    for (size_t i = 0; i < 20; i++) out[i] = static_cast<std::uint8_t>(h[i / 4] >> (24 - 8 * (i % 4)));
    return out;
}

std::string base64(const std::array<std::uint8_t, 20>& in) {
    static const char* abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string out;
    for (size_t i = 0; i < in.size(); i += 3) {
        const std::uint32_t a = in[i], b = i + 1 < in.size() ? in[i + 1] : 0u, c = i + 2 < in.size() ? in[i + 2] : 0u;
        const std::uint32_t v = (a << 16) | (b << 8) | c;
        out += abc[v >> 18];
        out += abc[(v >> 12) & 63];
        out += i + 1 < in.size() ? abc[(v >> 6) & 63] : '=';
        out += i + 2 < in.size() ? abc[v & 63] : '=';
    }
    return out;
}

std::string frame(std::uint8_t opcode, const std::string& body) {
    std::string f;
    f += static_cast<char>(0x80 | opcode);
    if (body.size() < 126) f += static_cast<char>(body.size());
    else if (body.size() < 65536) {
        f += static_cast<char>(126);
        f += static_cast<char>(body.size() >> 8);
        f += static_cast<char>(body.size() & 255);
    } else {
        f += static_cast<char>(127);
        for (int i = 7; i >= 0; i--) f += static_cast<char>((static_cast<std::uint64_t>(body.size()) >> (i * 8)) & 255);
    }
    return f + body;
}

std::string lower(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return s;
}

std::string header(const std::string& request, const std::string& name) {
    size_t at = request.find("\r\n");
    while (at != std::string::npos) {
        at += 2;
        const size_t end = request.find("\r\n", at);
        if (end == std::string::npos || end == at) return "";
        const std::string line = request.substr(at, end - at);
        const size_t colon = line.find(':');
        if (colon != std::string::npos && lower(line.substr(0, colon)) == name) {
            const size_t from = line.find_first_not_of(" \t", colon + 1), to = line.find_last_not_of(" \t");
            return from == std::string::npos ? "" : line.substr(from, to - from + 1);
        }
        at = end;
    }
    return "";
}

const char* mime(const std::string& path) {
    static const std::pair<const char*, const char*> kinds[] = {{".html", "text/html; charset=utf-8"}, {".js", "text/javascript; charset=utf-8"},
        {".css", "text/css; charset=utf-8"}, {".json", "application/json"}, {".png", "image/png"}, {".jpg", "image/jpeg"}, {".svg", "image/svg+xml"},
        {".mp3", "audio/mpeg"}, {".ogg", "audio/ogg"}, {".mp4", "video/mp4"}, {".woff2", "font/woff2"}, {".wasm", "application/wasm"}};
    const std::string p = lower(path);
    for (const auto& [end, type] : kinds) {
        const std::string e = end;
        if (p.size() >= e.size() && p.compare(p.size() - e.size(), e.size(), e) == 0) return type;
    }
    return "application/octet-stream";
}

std::string answer(const char* status, const char* type, const std::string& body) {
    return std::string("HTTP/1.1 ") + status + "\r\nContent-Type: " + type + "\r\nContent-Length: " + std::to_string(body.size())
        + "\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n" + body;
}

struct Client {
    Sock s = kBad;
    std::string in, out, message;
    bool ws = false, closing = false, dead = false;
};

// Only plain names inside the folder: no "..", no drive letters, no hidden files, no %xx tricks
bool safe_path(const std::string& p) {
    if (p.empty() || p[0] != '/' || p.size() > 200) return false;
    for (size_t i = 0; i < p.size(); i++) {
        const unsigned char c = static_cast<unsigned char>(p[i]);
        if (!std::isalnum(c) && c != '/' && c != '.' && c != '-' && c != '_') return false;
        if (c == '/' && i + 1 < p.size() && (p[i + 1] == '.' || p[i + 1] == '/')) return false;
    }
    return true;
}

// Reads whole frames from c.in. Returns false when the connection must end.
bool read_frames(Client& c, std::vector<std::string>& texts) {
    for (;;) {
        if (c.in.size() < 2) return true;
        const auto at = [&](size_t i) { return static_cast<std::uint8_t>(c.in[i]); };
        const bool fin = (at(0) & 0x80) != 0, masked = (at(1) & 0x80) != 0;
        const int opcode = at(0) & 15;
        std::uint64_t len = at(1) & 127;
        size_t head = 2;
        if (!masked) return false; // a browser always masks
        if (len == 126) {
            if (c.in.size() < 4) return true;
            len = (static_cast<std::uint64_t>(at(2)) << 8) | at(3);
            head = 4;
        } else if (len == 127) {
            if (c.in.size() < 10) return true;
            len = 0;
            for (size_t i = 2; i < 10; i++) len = (len << 8) | at(i);
            head = 10;
        }
        if (len > kMaxFrame || c.message.size() + len > kMaxFrame) return false;
        if (c.in.size() < head + 4 + len) return true;
        std::string body = c.in.substr(head + 4, static_cast<size_t>(len));
        for (size_t i = 0; i < body.size(); i++) body[i] = static_cast<char>(body[i] ^ c.in[head + i % 4]);
        c.in.erase(0, head + 4 + static_cast<size_t>(len));
        if (opcode == 8) {
            c.out += frame(8, body.substr(0, 2));
            c.closing = true;
            return true;
        }
        if (opcode == 9) c.out += frame(10, body);
        else if (opcode == 0 || opcode == 1) {
            c.message += body;
            if (fin) {
                texts.push_back(c.message);
                c.message.clear();
            }
        }
    }
}

// Answers one HTTP request; turns the client into a WebSocket for /tv
void serve(Client& c, const std::string& folder, int port) {
    const std::string request = c.in.substr(0, c.in.find("\r\n\r\n") + 4);
    c.in.erase(0, request.size());
    const std::string line = request.substr(0, request.find("\r\n"));
    const size_t a = line.find(' '), b = line.find(' ', a == std::string::npos ? a : a + 1);
    const std::string me = "127.0.0.1:" + std::to_string(port), local = "localhost:" + std::to_string(port), host = lower(header(request, "host"));
    c.closing = true;
    if (b == std::string::npos || line.compare(0, a, "GET") != 0) {
        c.out += answer("405 Method Not Allowed", "text/plain", "GET only");
        return;
    }
    // a web page elsewhere must not reach this server through a name of its own (DNS rebinding) ...
    if (host != me && host != local) {
        c.out += answer("403 Forbidden", "text/plain", "this server is for this computer only");
        return;
    }
    std::string path = line.substr(a + 1, b - a - 1);
    path = path.substr(0, path.find('?'));
    if (path == "/tv") {
        const std::string key = header(request, "sec-websocket-key"), origin = lower(header(request, "origin"));
        // ... and not by a WebSocket either, which browsers allow across sites
        if (key.empty() || (origin != "http://" + me && origin != "http://" + local)) {
            c.out += answer("403 Forbidden", "text/plain", "only for the receiver page");
            return;
        }
        c.out += "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: "
            + base64(sha1(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")) + "\r\n\r\n";
        c.ws = true;
        c.closing = false;
        return;
    }
    if (path == "/") path = "/index.html";
    std::string body;
    bool found = false;
    if (safe_path(path)) {
        std::ifstream f(std::filesystem::u8path(folder + path), std::ios::binary);
        if (f) {
            body.assign(std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>());
            found = !f.bad();
        }
    }
    c.out += found ? answer("200 OK", mime(path), body) : answer("404 Not Found", "text/plain", "not found: " + (safe_path(path) ? path : std::string("bad path")));
}

} // namespace

PageServer::PageServer(std::function<void(bool)> on_page, std::function<void(const std::string&)> on_text)
    : on_page_(std::move(on_page)), on_text_(std::move(on_text)) {}

int PageServer::open(int port, const std::string& folder) {
    close();
#ifdef _WIN32
    static const bool started = [] { WSADATA d; return WSAStartup(MAKEWORD(2, 2), &d) == 0; }();
    if (!started) return 0;
#endif
    std::error_code ec;
    if (!std::filesystem::exists(std::filesystem::u8path(folder + "/index.html"), ec)) return 0;
    const Sock s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s == kBad) return 0;
#ifndef _WIN32
    const int on = 1; // a port of a server that just closed. On Windows this would allow two servers on one port
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &on, sizeof on);
#endif
    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(static_cast<std::uint16_t>(port));
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t size = sizeof addr;
    if (bind(s, reinterpret_cast<sockaddr*>(&addr), sizeof addr) != 0 || listen(s, 8) != 0
        || getsockname(s, reinterpret_cast<sockaddr*>(&addr), &size) != 0) {
        sock_close(s);
        return 0;
    }
    sock_nonblocking(s);
    const int got = ntohs(addr.sin_port);
    thread_ = std::thread(&PageServer::run, this, static_cast<std::intptr_t>(s), folder, got, ++epoch_);
    return got;
}

void PageServer::close() {
    epoch_++;
    if (thread_.joinable()) thread_.join(); // it looks at epoch_ 50 times a second
}

void PageServer::send(const std::string& text) {
    std::lock_guard<std::mutex> lock(mx_);
    if (connected_ && outgoing_.size() + text.size() < kMaxQueue) outgoing_ += frame(1, text);
}

void PageServer::run(std::intptr_t listener, std::string folder, int port, std::uint64_t epoch) {
    const Sock ls = static_cast<Sock>(listener);
    std::vector<Client> clients;
    while (epoch_ == epoch) {
        std::vector<pollfd> fds(1 + clients.size());
        fds[0].fd = ls;
        fds[0].events = POLLIN;
        for (size_t i = 0; i < clients.size(); i++) {
            fds[i + 1].fd = clients[i].s;
            fds[i + 1].events = static_cast<short>(POLLIN | (clients[i].out.empty() ? 0 : POLLOUT));
        }
        if (poll(fds.data(), static_cast<unsigned>(fds.size()), 20) < 0) std::this_thread::sleep_for(std::chrono::milliseconds(20));

        for (size_t i = 0; i < clients.size(); i++) {
            Client& c = clients[i];
            if (fds[i + 1].revents & (POLLIN | POLLHUP | POLLERR)) {
                char b[16384];
                for (int turn = 0; turn < 64; turn++) {
                    const auto n = recv(c.s, b, sizeof b, 0);
                    if (n > 0) c.in.append(b, static_cast<size_t>(n));
                    else {
                        if (n == 0 || !sock_would_block()) c.dead = true;
                        break;
                    }
                }
            }
            if (!c.ws && !c.closing) {
                if (c.in.find("\r\n\r\n") != std::string::npos) {
                    serve(c, folder, port);
                    if (c.ws) {
                        // one screen: a new page takes the place of the old one
                        for (Client& o : clients) if (&o != &c && o.ws) o.closing = true;
                        {
                            std::lock_guard<std::mutex> lock(mx_);
                            connected_ = true;
                            outgoing_.clear();
                        }
                        on_page_(true);
                    }
                } else if (c.in.size() > kMaxRequest) c.dead = true;
            }
            if (c.ws && !c.closing) {
                std::vector<std::string> texts;
                if (!read_frames(c, texts)) c.dead = true;
                for (const std::string& t : texts) on_text_(t);
                std::lock_guard<std::mutex> lock(mx_);
                c.out += outgoing_;
                outgoing_.clear();
            }
            for (int turn = 0; turn < 64 && !c.out.empty() && !c.dead; turn++) {
#ifdef MSG_NOSIGNAL
                const int flags = MSG_NOSIGNAL;
#else
                const int flags = 0;
#endif
                const auto n = ::send(c.s, c.out.data(), static_cast<int>(std::min<size_t>(c.out.size(), 65536)), flags);
                if (n > 0) c.out.erase(0, static_cast<size_t>(n));
                else {
                    if (!sock_would_block()) c.dead = true;
                    break;
                }
            }
            if (c.closing && c.out.empty()) c.dead = true;
        }
        bool lost = false;
        for (size_t i = clients.size(); i-- > 0;) {
            if (!clients[i].dead) continue;
            lost = lost || clients[i].ws;
            sock_close(clients[i].s);
            clients.erase(clients.begin() + static_cast<std::ptrdiff_t>(i));
        }
        if (lost && std::none_of(clients.begin(), clients.end(), [](const Client& c) { return c.ws && !c.closing; })) {
            {
                std::lock_guard<std::mutex> lock(mx_);
                connected_ = false;
            }
            on_page_(false);
        }
        if (fds[0].revents & POLLIN) {
            const Sock n = accept(ls, nullptr, nullptr);
            if (n != kBad) {
                if (clients.size() >= kMaxClients) sock_close(n);
                else {
                    sock_nonblocking(n);
#ifdef SO_NOSIGPIPE
                    const int on = 1;
                    setsockopt(n, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
#endif
                    Client c;
                    c.s = n;
                    clients.push_back(std::move(c));
                }
            }
        }
    }
    for (Client& c : clients) {
        if (c.ws) ::send(c.s, "\x88\x00", 2, 0);
        sock_close(c.s);
    }
    sock_close(ls);
    std::lock_guard<std::mutex> lock(mx_);
    connected_ = false;
    outgoing_.clear();
}
