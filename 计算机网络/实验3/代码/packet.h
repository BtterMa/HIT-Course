#pragma once
#include "common.h"

#include <linux/if_packet.h>
#include <net/ethernet.h>
#include <net/if.h>
#include <net/if_arp.h>
#include <netinet/ip.h>
#include <netinet/udp.h>
#include <sys/ioctl.h>

#include <algorithm>
#include <array>
#include <vector>

using Mac = std::array<uint8_t, ETH_ALEN>;
constexpr uint16_t SOURCE_PORT = 9700;
constexpr uint16_t DEST_PORT = 9702;
constexpr size_t IP_HEADER_SIZE = 20;
constexpr size_t UDP_HEADER_SIZE = 8;
static_assert(sizeof(ethhdr) == 14 && sizeof(iphdr) == 20 && sizeof(udphdr) == 8);

inline Mac parse_mac(const std::string& text) {
    Mac mac{};
    if (text.size() != 17) throw std::runtime_error("无效的 MAC 地址：" + text);
    for (size_t i = 0; i < mac.size(); ++i) {
        auto hex = text.substr(i * 3, 2);
        if ((i < 5 && text[i * 3 + 2] != ':') ||
            hex.find_first_not_of("0123456789abcdefABCDEF") != std::string::npos)
            throw std::runtime_error("无效的 MAC 地址：" + text);
        mac[i] = static_cast<uint8_t>(std::stoul(hex, nullptr, 16));
    }
    return mac;
}

inline std::string mac_string(const uint8_t* mac) {
    std::ostringstream out;
    out << std::hex << std::setfill('0');
    for (int i = 0; i < ETH_ALEN; ++i) {
        if (i != 0) out << ':';
        out << std::setw(2) << static_cast<unsigned>(mac[i]);
    }
    return out.str();
}

struct Interface {
    std::string name;
    int index;
    Mac mac;
    uint32_t ip;
    int mtu;
};

// 通过 ioctl 读取真实接口信息，不硬编码本机 MAC、IP 和网卡索引。
inline Interface get_interface(int fd, const std::string& name) {
    if (name.empty() || name.size() >= IFNAMSIZ)
        throw std::runtime_error("无效的网卡接口名：" + name);
    ifreq request{};
    std::memcpy(request.ifr_name, name.c_str(), name.size() + 1);
    check_system(ioctl(fd, SIOCGIFINDEX, &request) < 0, "读取接口索引（SIOCGIFINDEX）失败：" + name);
    Interface iface{};
    iface.name = name;
    iface.index = request.ifr_ifindex;
    check_system(ioctl(fd, SIOCGIFHWADDR, &request) < 0, "读取 MAC 地址（SIOCGIFHWADDR）失败：" + name);
    if (request.ifr_hwaddr.sa_family != ARPHRD_ETHER)
        throw std::runtime_error(name + " 不是以太网接口");
    std::memcpy(iface.mac.data(), request.ifr_hwaddr.sa_data, ETH_ALEN);
    check_system(ioctl(fd, SIOCGIFADDR, &request) < 0, "读取 IPv4 地址（SIOCGIFADDR）失败：" + name);
    sockaddr_in address{};
    std::memcpy(&address, &request.ifr_addr, sizeof(address));
    iface.ip = address.sin_addr.s_addr;
    check_system(ioctl(fd, SIOCGIFMTU, &request) < 0, "读取 MTU（SIOCGIFMTU）失败：" + name);
    iface.mtu = request.ifr_mtu;
    return iface;
}

inline void bind_packet(int fd, int index) {
    sockaddr_ll address{};
    address.sll_family = AF_PACKET;
    address.sll_protocol = htons(ETH_P_IP);
    address.sll_ifindex = index;
    check_system(bind(fd, reinterpret_cast<sockaddr*>(&address), sizeof(address)) < 0,
                 "绑定 AF_PACKET 接口（bind）失败");
}

// 按网络字节序逐字节累加，避免直接读取未对齐 unsigned short 的问题。
inline uint16_t checksum(const uint8_t* data, size_t length) {
    uint32_t sum = 0;
    for (; length >= 2; data += 2, length -= 2)
        sum += (static_cast<uint32_t>(data[0]) << 8) | data[1];
    if (length != 0) sum += static_cast<uint32_t>(data[0]) << 8;
    while ((sum >> 16) != 0) sum = (sum & 0xffff) + (sum >> 16);
    return static_cast<uint16_t>(~sum);
}

// 完整封装顺序：[以太网头 14B][IPv4 头 20B][UDP 头 8B][消息]。
inline std::vector<uint8_t> build_packet(const Interface& iface, const Mac& next_mac,
        uint32_t destination, uint16_t source_port, uint16_t destination_port,
        const std::string& message, uint8_t ttl = 64) {

    const size_t ip_length = IP_HEADER_SIZE + UDP_HEADER_SIZE + message.size();
    if (ip_length > 65535 || ip_length > static_cast<size_t>(iface.mtu))
        throw std::runtime_error("消息封装后超过 IPv4 长度上限或接口 MTU，请缩短消息");
    //填写以太网首部
    std::vector<uint8_t> frame(sizeof(ethhdr) + ip_length, 0);
    ethhdr ethernet{};
    std::memcpy(ethernet.h_source, iface.mac.data(), ETH_ALEN);//把本机网卡的 MAC 地址复制到源 MAC字段
    std::memcpy(ethernet.h_dest, next_mac.data(), ETH_ALEN);//下一跳MAC
    ethernet.h_proto = htons(ETH_P_IP);
    std::memcpy(frame.data(), &ethernet, sizeof(ethernet));//把填好的以太网首部复制到 frame 的最开始

    //填IP首部
    iphdr ip{};
    ip.version = 4;
    ip.ihl = 5;
    ip.tos = 0;
    ip.tot_len = htons(static_cast<uint16_t>(ip_length));
    static uint16_t identification = 0x1c46;
    ip.id = htons(identification++); // 把当前标识号写入 IPv4 首部，然后让计数器加一
    ip.frag_off = htons(IP_DF);
    ip.ttl = ttl;
    ip.protocol = IPPROTO_UDP;
    ip.saddr = iface.ip;//源 IP 填本机出口网卡的 IP
    ip.daddr = destination;//目的 IP 填最终接收主机的 IP
    //写入校验和为零的首部，供计算使用
    std::memcpy(frame.data() + sizeof(ethhdr), &ip, sizeof(ip));
    ip.check = htons(checksum(frame.data() + sizeof(ethhdr), sizeof(ip)));
    //写入带正确校验和的最终首部
    std::memcpy(frame.data() + sizeof(ethhdr), &ip, sizeof(ip));


    //填UDP首部
    udphdr udp{};
    udp.source = htons(source_port);//UDP 源端口
    udp.dest = htons(destination_port);
    udp.len = htons(static_cast<uint16_t>(UDP_HEADER_SIZE + message.size()));
    udp.check = 0; //不使用 UDP 校验和；IPv4 首部校验和必须计算。
    std::memcpy(frame.data() + sizeof(ethhdr) + IP_HEADER_SIZE, &udp, sizeof(udp));
    std::memcpy(frame.data() + sizeof(ethhdr) + IP_HEADER_SIZE + UDP_HEADER_SIZE,
                message.data(), message.size());
    return frame;
}

struct Packet {
    ethhdr ethernet{};
    iphdr ip{};
    udphdr udp{};
    size_t header_length = 0;
    size_t frame_length = 0;
    std::string message;
};

// AF_INET/SOCK_RAW 从 IPv4 首部开始接收；AF_PACKET 再在外层处理以太网首部。
inline bool parse_ipv4_udp(const uint8_t* ip_data, size_t length, Packet& packet) {
    if (length < IP_HEADER_SIZE + UDP_HEADER_SIZE) return false;
    std::memcpy(&packet.ip, ip_data, sizeof(iphdr));
    packet.header_length = static_cast<size_t>(packet.ip.ihl) * 4;
    if (packet.ip.version != 4 || packet.header_length < IP_HEADER_SIZE ||
        packet.ip.protocol != IPPROTO_UDP) return false;
    const size_t total = ntohs(packet.ip.tot_len);
    if (total < packet.header_length + UDP_HEADER_SIZE || total > length)
        return false;
    if ((ntohs(packet.ip.frag_off) & (IP_MF | IP_OFFMASK)) != 0) return false;
    if (checksum(ip_data, packet.header_length) != 0) return false;
    std::memcpy(&packet.udp, ip_data + packet.header_length, sizeof(udphdr));
    const size_t udp_length = ntohs(packet.udp.len);
    if (udp_length < UDP_HEADER_SIZE || udp_length != total - packet.header_length) return false;
    packet.frame_length = total;
    packet.message.assign(reinterpret_cast<const char*>(ip_data + packet.header_length
                            + UDP_HEADER_SIZE), udp_length - UDP_HEADER_SIZE);
    return true;
}

// 先检查长度再解析，按 IPv4/UDP 长度提取消息，忽略以太网填充字节。
inline bool parse_packet(const uint8_t* frame, size_t length, Packet& packet) {
    if (length < sizeof(ethhdr)) return false;
    std::memcpy(&packet.ethernet, frame, sizeof(ethhdr));
    if (ntohs(packet.ethernet.h_proto) != ETH_P_IP ||
        !parse_ipv4_udp(frame + sizeof(ethhdr), length - sizeof(ethhdr), packet))
        return false;
    packet.frame_length += sizeof(ethhdr);
    return true;
}

inline bool is_lab_packet(const Packet& packet) {
    const auto source = ntohs(packet.udp.source), destination = ntohs(packet.udp.dest);
    return (source == SOURCE_PORT && destination == DEST_PORT) ||
           (source == DEST_PORT && destination == SOURCE_PORT);
}

inline void print_packet(const std::string& action, const std::string& iface,
                         const Packet& packet, bool include_ethernet = true) {
    std::cout << '[' << timestamp() << "] " << action << " 接口=" << iface;
    if (include_ethernet)
        std::cout << " 源MAC=" << mac_string(packet.ethernet.h_source)
                  << " 目的MAC=" << mac_string(packet.ethernet.h_dest);
    std::cout << " 源IP=" << ip_string(packet.ip.saddr)
              << " 目的IP=" << ip_string(packet.ip.daddr)
              << " TTL=" << static_cast<unsigned>(packet.ip.ttl)
              << " 源端口=" << ntohs(packet.udp.source)
              << " 目的端口=" << ntohs(packet.udp.dest)
              << " IPv4首部校验=通过 | 消息=" << packet.message << std::endl;
}

inline void send_packet(int fd, const Interface& iface, const std::vector<uint8_t>& frame) {
    if (frame.size() - sizeof(ethhdr) > static_cast<size_t>(iface.mtu))
        throw std::runtime_error("IPv4 数据报超过出口接口 MTU");
    sockaddr_ll target{};
    target.sll_family = AF_PACKET;
    target.sll_protocol = htons(ETH_P_IP);
    target.sll_ifindex = iface.index;
    target.sll_halen = ETH_ALEN;
    std::memcpy(target.sll_addr, frame.data(), ETH_ALEN);
    auto sent = sendto(fd, frame.data(), frame.size(), 0,
                       reinterpret_cast<sockaddr*>(&target), sizeof(target));
    check_system(sent < 0, "发送以太网帧（sendto AF_PACKET）失败");
    if (static_cast<size_t>(sent) != frame.size()) throw std::runtime_error("以太网帧未完整发送");
}

// 路由器仅修改逐跳变化的 MAC、TTL 和首部校验和，端到端 IP、UDP 端口保持不变。
inline void update_for_forwarding(std::vector<uint8_t>& frame, const Interface& outgoing,
                                  const Mac& next_mac, Packet& packet) {
    --packet.ip.ttl; // 调用者先判断 TTL > 1，防止减到 0 或无符号回绕。
    packet.ip.check = 0;
    std::memcpy(frame.data() + sizeof(ethhdr), &packet.ip, sizeof(iphdr));
    packet.ip.check = htons(checksum(frame.data() + sizeof(ethhdr), packet.header_length));
    std::memcpy(frame.data() + sizeof(ethhdr), &packet.ip, sizeof(iphdr));
    std::memcpy(packet.ethernet.h_source, outgoing.mac.data(), ETH_ALEN);
    std::memcpy(packet.ethernet.h_dest, next_mac.data(), ETH_ALEN);
    std::memcpy(frame.data(), &packet.ethernet, sizeof(ethhdr));
}
