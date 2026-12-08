#include "forwarding.h"
#include <map>

// 内容 3、4：单网口转发；内容 5、6：同一程序按照转发表选择两个不同的出口。
int main(int argc, char* argv[]) {
    try {
        if (argc < 3) {
            std::cerr << "用法：sudo ./forward_ip 路由文件 接收接口 [接收接口 ...]\n";
            return 1;
        }

        Socket socket_fd(socket(AF_PACKET, SOCK_RAW, htons(ETH_P_IP)));
        // 路由表负责保存配置；转发表在启动时生成，负责逐包查找。
        const auto routes = initialize_route_table(argv[1]);
        const auto forwarding_table = build_forwarding_table(socket_fd.get(), routes);

        //创建接受接口登记表
        std::map<int, Interface> interfaces;
        // 创建一个映射表，可以根据接收接口索引迅速查到对应网卡
        for (int i = 2; i < argc; ++i) {
            auto iface = get_interface(socket_fd.get(), argv[i]);
            interfaces.emplace(iface.index, iface);
        }
        std::cout << "静态路由表（配置） 条目数=" << routes.size() << std::endl;
        for (const auto& entry : routes) {
            std::cout << "路由条目 目的网段=" << ip_string(entry.dest) << '/' << entry.prefix_length
                      << " 下一跳IP=" << ip_string(entry.gateway)
                      << " 出口接口=" << entry.interface_name
                      << " 下一跳MAC=" << mac_string(entry.target_mac.data()) << std::endl;
        }
        std::cout << "转发表（由路由表生成，按最长前缀优先查找） 条目数="
                  << forwarding_table.size() << std::endl;
        for (const auto& entry : forwarding_table) {
            std::cout << "转发表条目 目的前缀=" << ip_string(entry.prefix) << '/' << entry.prefix_length
                      << " 下一跳IP=" << ip_string(entry.next_hop)
                      << " 出口接口=" << entry.outgoing.name
                      << " 接口索引=" << entry.outgoing.index
                      << " 出口MAC=" << mac_string(entry.outgoing.mac.data())
                      << " 下一跳MAC=" << mac_string(entry.next_hop_mac.data())
                      << " MTU=" << entry.outgoing.mtu << std::endl;
        }
        // 准备接收缓冲区
        std::array<uint8_t, 65536> buffer{};
        std::cout << "路由转发端已就绪" << std::endl;
        while (true) {
            sockaddr_ll source{};
            socklen_t source_length = sizeof(source);
            //接收帧
            auto received = recvfrom(socket_fd.get(), buffer.data(), buffer.size(), 0,
                                     reinterpret_cast<sockaddr*>(&source), &source_length);
            check_system(received < 0, "接收以太网帧（recvfrom）失败");
            //检查长度、IPv4 首部校验和、实验端口、目的 MAC
            auto incoming = interfaces.find(source.sll_ifindex);
            if (source.sll_pkttype == PACKET_OUTGOING || incoming == interfaces.end()) continue;
            Packet packet;
            if (!parse_packet(buffer.data(), static_cast<size_t>(received), packet) ||
                !is_lab_packet(packet) ||
                std::memcmp(packet.ethernet.h_dest, incoming->second.mac.data(), ETH_ALEN) != 0)
                continue; 
            print_packet("接收", incoming->second.name, packet);
            //TTL≤1 则丢弃
            if (packet.ip.ttl <= 1) {
                std::cout << "丢弃：TTL 已耗尽" << std::endl;
                continue;
            }
            //改用查转发表
            const auto* entry = lookup_forwarding_entry(forwarding_table, packet.ip.daddr);
            if (entry == nullptr) {
                std::cout << "丢弃：转发表中没有匹配项，目的IP=" << ip_string(packet.ip.daddr) << std::endl;
                continue;
            }
            if (ntohs(packet.ip.tot_len) > entry->outgoing.mtu) {
                std::cout << "丢弃：IPv4 数据报超过出口接口 MTU" << std::endl;
                continue;
            }
            //更新 MAC、TTL、IPv4 首部校验和
            std::vector<uint8_t> frame(buffer.begin(), buffer.begin() + packet.frame_length);
            update_for_forwarding(frame, entry->outgoing, entry->next_hop_mac, packet);
            //选定出口发送
            send_packet(socket_fd.get(), entry->outgoing, frame);
            print_packet("转发 下一跳IP=" + ip_string(entry->next_hop),
                         entry->outgoing.name, packet);
        }
    } catch (const std::exception& error) {
        std::cerr << "错误：" << error.what() << '\n';
        return 1;
    }
}
