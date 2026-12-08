#include "packet.h"

// 补充演示 AF_INET/SOCK_RAW：内核剥离以太网首部，交付 IPv4 首部及其负载。
// 仍由 send_ip/forward_ip 构造和转发数据；此程序只负责目的主机的接收。
int main(int argc, char* argv[]) {
    try {
        if (argc < 2 || argc > 3 || (argc == 3 && std::string(argv[2]) != "--once")) {
            std::cerr << "用法：sudo ./recv_inet 接口名 [--once]\n";
            return 1;
        }
        Socket socket_fd(socket(AF_INET, SOCK_RAW, IPPROTO_UDP));
        auto iface = get_interface(socket_fd.get(), argv[1]);
        check_system(setsockopt(socket_fd.get(), SOL_SOCKET, SO_BINDTODEVICE,
                               iface.name.c_str(), iface.name.size() + 1) < 0,
                     "绑定接收网卡（SO_BINDTODEVICE）失败");
        sockaddr_in local{};
        local.sin_family = AF_INET;
        local.sin_addr.s_addr = iface.ip;
        check_system(bind(socket_fd.get(), reinterpret_cast<sockaddr*>(&local), sizeof(local)) < 0,
                     "绑定 AF_INET 原始套接字（bind）失败");
        std::array<uint8_t, 65536> buffer{};
        std::cout << "AF_INET 原始套接字接收端已就绪 接口=" << iface.name
                  << " 本机IP=" << ip_string(iface.ip) << std::endl;
        while (true) {
            auto received = recvfrom(socket_fd.get(), buffer.data(), buffer.size(), 0,
                                     nullptr, nullptr);
            if (received < 0 && errno == EINTR) continue;
            check_system(received < 0, "接收 IPv4 数据报（recvfrom AF_INET）失败");
            Packet packet;
            if (!parse_ipv4_udp(buffer.data(), static_cast<size_t>(received), packet) ||
                packet.ip.daddr != iface.ip || packet.ip.ttl == 0 ||
                ntohs(packet.udp.source) != SOURCE_PORT || ntohs(packet.udp.dest) != DEST_PORT)
                continue;
            // AF_INET 没有交付 MAC 首部，因此日志只显示实际收到的网络层及 UDP 信息。
            print_packet("AF_INET 原始套接字接收并交付", iface.name, packet, false);
            if (argc == 3) return 0;
        }
    } catch (const std::exception& error) {
        std::cerr << "错误：" << error.what() << '\n';
        return 1;
    }
}
