#pragma once

// Linux 公共套接字辅助函数，保留指导书的 socket/bind/sendto/recvfrom 调用方式。
#include <arpa/inet.h>
#include <sys/socket.h>
#include <unistd.h>

#include <cerrno>
#include <chrono>
#include <cstring>
#include <ctime>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>

inline void check_system(bool failed, const std::string& operation) {
    if (failed) throw std::runtime_error(operation + ": " + std::strerror(errno));
}

class Socket {
public:
    explicit Socket(int fd) : fd_(fd) { check_system(fd < 0, "创建套接字（socket）失败"); }
    ~Socket() { close(fd_); }
    Socket(const Socket&) = delete;
    Socket& operator=(const Socket&) = delete;
    int get() const { return fd_; }
private:
    int fd_;
};

// IPv4 地址始终保存为网络字节序，交给 inet_ntop、IP 首部及 sockaddr_in 使用。
inline uint32_t parse_ip(const std::string& text) {
    in_addr address{};
    if (inet_pton(AF_INET, text.c_str(), &address) != 1)
        throw std::runtime_error("无效的 IPv4 地址：" + text);
    return address.s_addr;
}

inline std::string ip_string(uint32_t ip) {
    char text[INET_ADDRSTRLEN]{};
    if (inet_ntop(AF_INET, &ip, text, sizeof(text)) == nullptr)
        throw std::runtime_error("IPv4 地址转换（inet_ntop）失败");
    return text;
}

inline sockaddr_in udp_address(const std::string& ip, uint16_t port) {
    sockaddr_in address{};
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = parse_ip(ip);
    return address;
}

inline void bind_udp(int fd, uint16_t port) {
    auto address = udp_address("0.0.0.0", port);
    check_system(bind(fd, reinterpret_cast<sockaddr*>(&address), sizeof(address)) < 0,
                 "绑定 UDP 端口（bind）失败");
}

inline std::string timestamp() {
    const auto now = std::chrono::system_clock::now();
    const auto time = std::chrono::system_clock::to_time_t(now);
    tm local{};
    localtime_r(&time, &local);
    auto milliseconds = std::chrono::duration_cast<std::chrono::milliseconds>(
        now.time_since_epoch()).count() % 1000;
    std::ostringstream out;
    out << std::put_time(&local, "%Y-%m-%d %H:%M:%S") << '.'
        << std::setfill('0') << std::setw(3) << milliseconds;
    return out.str();
}

inline void log_message(const std::string& action, const std::string& message) {
    std::cout << '[' << timestamp() << "] " << action << " | 消息=" << message << std::endl;
}

inline void send_udp(int fd, const sockaddr_in& target, const char* data, size_t length) {
    auto sent = sendto(fd, data, length, 0,
                       reinterpret_cast<const sockaddr*>(&target), sizeof(target));
    check_system(sent < 0, "发送 UDP 数据报（sendto）失败");
    if (static_cast<size_t>(sent) != length) throw std::runtime_error("UDP 数据报未完整发送");
}
