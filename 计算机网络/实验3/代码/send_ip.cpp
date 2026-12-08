#include "packet.h"
#include <poll.h>

// 内容 3～6 的源主机。原始套接字

int main(int argc, char* argv[]) {
    try {
        if (argc < 4 || argc > 5 || (argc == 5 && std::string(argv[4]) != "--reply")) {
            std::cerr << "用法：sudo ./send_ip 接口名 目的IP 下一跳MAC [--reply]\n";
            return 1;
        }

        Socket socket_fd(socket(AF_PACKET, SOCK_RAW, htons(ETH_P_IP)));//允许程序处理链路层帧

        auto iface = get_interface(socket_fd.get(), argv[1]);//获取出口网卡的IP、MAC等
        auto destination = parse_ip(argv[2]);
        auto next_mac = parse_mac(argv[3]);
        bind_packet(socket_fd.get(), iface.index); // 手工构造报文；发包前绑定接收，避免先发后监听。

        auto send_message = [&](const std::string& message) {
            auto frame = build_packet(iface, next_mac, destination, SOURCE_PORT, DEST_PORT, message);
            //发送
            send_packet(socket_fd.get(), iface, frame);
            Packet packet;
            if (!parse_packet(frame.data(), frame.size(), packet))
                throw std::runtime_error("无法解析刚构造的报文");
            print_packet("发送", iface.name, packet);
        };
        if (argc != 5) {
            std::cout << "请输入消息，每行一条；输入 /quit 退出。\n";
            for (std::string message; std::getline(std::cin, message) && message != "/quit"; )
                send_message(message);
            return 0;
        }

        send_message("Hello, this is a test message.");
        const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(10);
        std::array<uint8_t, 65536> buffer{};
        while (std::chrono::steady_clock::now() < deadline) {
            pollfd pending{socket_fd.get(), POLLIN, 0};
            int remaining = static_cast<int>(std::chrono::duration_cast<std::chrono::milliseconds>(
                deadline - std::chrono::steady_clock::now()).count());
            int result = poll(&pending, 1, std::max(1, remaining));
            if (result < 0 && errno == EINTR) continue;
            check_system(result < 0, "等待回复（poll）失败");
            if (result == 0) break;
            sockaddr_ll source{};
            socklen_t source_length = sizeof(source);
            auto received = recvfrom(socket_fd.get(), buffer.data(), buffer.size(), 0,
                                     reinterpret_cast<sockaddr*>(&source), &source_length);
            check_system(received < 0, "接收以太网帧（recvfrom）失败");
            Packet packet;
            if (source.sll_pkttype == PACKET_OUTGOING ||
                !parse_packet(buffer.data(), static_cast<size_t>(received), packet)) continue;
            if (std::memcmp(packet.ethernet.h_dest, iface.mac.data(), ETH_ALEN) != 0 ||
                packet.ip.daddr != iface.ip || packet.ip.saddr != destination ||
                ntohs(packet.udp.dest) != SOURCE_PORT || ntohs(packet.udp.source) != DEST_PORT ||
                packet.ip.ttl == 0) continue;
            print_packet("收到回复", iface.name, packet); // 本地交付不再减少 TTL。
            return 0;
        }
        throw std::runtime_error("等待回复超时（10 秒）");
    } catch (const std::exception& error) {
        std::cerr << "错误：" << error.what() << '\n';
        return 1;
    }
}
