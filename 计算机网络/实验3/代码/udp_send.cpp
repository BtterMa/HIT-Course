#include "common.h"

// 内容 1、2：A 向 B:12345 发送。--once 

int main(int argc, char* argv[]) {
    try {
        if (argc < 2 || argc > 3 || (argc == 3 && std::string(argv[2]) != "--once")) {
            std::cerr << "用法：./udp_send B的IP [--once]\n";
            return 1;
        }
        //IPv4,数据报，UDP
        Socket socket_fd(socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP));

        //发送目标是B的12345端口，带不带once
        auto target = udp_address(argv[1], 12345);
        auto send_message = [&](const std::string& message) {
            if (message.size() > 65507) throw std::runtime_error("消息超过 UDP 长度上限（65507 字节）");
            send_udp(socket_fd.get(), target, message.data(), message.size());
            log_message("A 发送 -> " + std::string(argv[1]) + ":12345", message);
        };
        if (argc == 3) {
            send_message("Hello, this is a UDP datagram!");
        } else {
            std::cout << "请输入消息，每行一条；输入 /quit 退出。\n";
            for (std::string message; std::getline(std::cin, message) && message != "/quit"; )
                send_message(message);
        }
    } catch (const std::exception& error) {
        std::cerr << "错误：" << error.what() << '\n';
        return 1;
    }
}
