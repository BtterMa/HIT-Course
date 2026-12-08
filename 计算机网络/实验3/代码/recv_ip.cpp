#include "packet.h"

// 内容 3～5 的目的主机；--reply 对应内容 6，收到请求后经原来的下一跳回复。
int main(int argc, char* argv[]) {
    try {
        if (argc < 2 || argc > 3 || (argc == 3 && std::string(argv[2]) != "--reply")) {
            std::cerr << "用法：sudo ./recv_ip 接口名 [--reply]\n";
            return 1;
        }
        //创建套接字、选择接收网卡
        Socket socket_fd(socket(AF_PACKET, SOCK_RAW, htons(ETH_P_IP)));
        auto iface = get_interface(socket_fd.get(), argv[1]);
        //把套接字绑定到指定接口
        bind_packet(socket_fd.get(), iface.index);
        std::array<uint8_t, 65536> buffer{};
        std::cout << "接收端已就绪 接口=" << iface.name
                  << " 本机IP=" << ip_string(iface.ip) << std::endl;
        while (true) {
            sockaddr_ll source{};
            socklen_t source_length = sizeof(source);
            //等待与接收
            auto received = recvfrom(socket_fd.get(), buffer.data(), buffer.size(), 0,
                                     reinterpret_cast<sockaddr*>(&source), &source_length);

            check_system(received < 0, "接收以太网帧（recvfrom）失败");
            //解析并筛选报文
            Packet packet;
            if (source.sll_pkttype == PACKET_OUTGOING ||
                !parse_packet(buffer.data(), static_cast<size_t>(received), packet) ||
                std::memcmp(packet.ethernet.h_dest, iface.mac.data(), ETH_ALEN) != 0 ||
                packet.ip.daddr != iface.ip || packet.ip.ttl == 0 ||
                ntohs(packet.udp.source) != SOURCE_PORT || ntohs(packet.udp.dest) != DEST_PORT)
                continue;
            print_packet("接收并交付", iface.name, packet); // 到达终点，不修改 TTL。
            //启用reply构造的回复
            if (argc == 3) {
                Mac gateway_mac{};
                std::memcpy(gateway_mac.data(), packet.ethernet.h_source, ETH_ALEN);
                // 回程先交给刚才的路由器，不能把远端主机的 MAC 当作本地下一跳。
                auto reply = build_packet(iface, gateway_mac, packet.ip.saddr,
                    ntohs(packet.udp.dest), ntohs(packet.udp.source),
                    "Hello! Got your message loud and clear.");
                send_packet(socket_fd.get(), iface, reply);
                Packet reply_packet;
                if (!parse_packet(reply.data(), reply.size(), reply_packet))
                    throw std::runtime_error("无法解析刚构造的回复报文");
                print_packet("发送回复", iface.name, reply_packet);
            }
        }
    } catch (const std::exception& error) {
        std::cerr << "错误：" << error.what() << '\n';
        return 1;
    }
}
