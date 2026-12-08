#pragma once
#include "packet.h"
#include <fstream>

// 路由表保存静态配置，不直接用于逐包转发，也不保存已解析的网卡信息。
struct route_entry {
    uint32_t dest;
    uint32_t gateway;//下一跳IP
    uint32_t netmask;
    std::string interface_name;//配置的出口接口名
    Mac target_mac;//实验采用静态下一跳 MAC，生成转发表时使用
    int prefix_length;//前缀长度
};

// 从文本文件读取配置，解析地址并检查掩码；网卡解析留给转发表生成阶段。
inline std::vector<route_entry> initialize_route_table(const std::string& filename) {
    std::ifstream input(filename);
    if (!input) throw std::runtime_error("无法打开路由表文件：" + filename);
    std::vector<route_entry> table;
    std::string line;
    int line_number = 0;
    while (std::getline(input, line)) {
        ++line_number;
        line = line.substr(0, line.find('#'));
        std::istringstream fields(line);
        std::string dest, mask, gateway, iface, mac, extra;
        if (!(fields >> dest)) continue;
        if (!(fields >> mask >> gateway >> iface >> mac) || (fields >> extra))
            throw std::runtime_error("路由表格式错误，行号：" + std::to_string(line_number));
        route_entry entry{};
        entry.dest = parse_ip(dest);
        entry.netmask = parse_ip(mask);
        entry.gateway = parse_ip(gateway);
        entry.interface_name = iface;
        entry.target_mac = parse_mac(mac);
        uint32_t bits = ntohl(entry.netmask);
        bool zero_seen = false;
        for (int bit = 31; bit >= 0; --bit) {
            if ((bits & (uint32_t{1} << bit)) != 0) {
                if (zero_seen) throw std::runtime_error("子网掩码中的 1 不连续：" + mask);
                ++entry.prefix_length;
            } else {
                zero_seen = true;
            }
        }
        entry.dest &= entry.netmask;
        table.push_back(entry);
    }
    if (table.empty()) throw std::runtime_error("路由表为空");
    return table;
}

