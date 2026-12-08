#pragma once
#include "routing.h"

// 转发表保存已经准备好的转发信息，收包后无需重新查询网卡。
struct forwarding_entry {
    uint32_t prefix;//目的网络
    uint32_t netmask;//掩码
    int prefix_length;//前缀长度
    uint32_t next_hop;//下一跳 IP
    Interface outgoing;//出口网卡信息
    Mac next_hop_mac;//下一跳MAC
};

// 启动时将静态路由转换为独立的转发表，并解析出口接口的索引、MAC、IP、MTU。
// 本实验没有动态路由协议或度量值选路；相同长度的匹配保持配置文件中的先后顺序。
inline std::vector<forwarding_entry> build_forwarding_table(
        int fd, const std::vector<route_entry>& routes) {
    std::vector<forwarding_entry> table;
    table.reserve(routes.size());
    for (const auto& route : routes) {
        table.push_back({route.dest, route.netmask, route.prefix_length, route.gateway,
                         get_interface(fd, route.interface_name), route.target_mac});
    }
    // 长前缀排在前面，逐包查找时首个匹配就是最长前缀匹配。
    std::stable_sort(table.begin(), table.end(),
        [](const forwarding_entry& left, const forwarding_entry& right) {
            return left.prefix_length > right.prefix_length;
        });
    return table;
}

// table 必须由 build_forwarding_table() 生成，已经按前缀长度降序排列。
inline const forwarding_entry* lookup_forwarding_entry(
        const std::vector<forwarding_entry>& table, uint32_t dest_ip) {
    for (const auto& entry : table) {
        if ((dest_ip & entry.netmask) == entry.prefix) return &entry;
    }
    return nullptr;
}
