#include "common.h"
#include <array>

// 内容 1、2：B 监听 12345，将收到的完整 UDP 数据报转发给 C:54321。
int main(int argc, char* argv[]) {
    try {
        if (argc < 2 || argc > 3 || (argc == 3 && std::string(argv[2]) != "--once")) {
            std::cerr << "用法：./udp_forward C的IP [--once]\n";
            return 1;
        }
        Socket socket_fd(socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP));
        //B先bind到本机12345端口
        bind_udp(socket_fd.get(), 12345);
        auto target = udp_address(argv[1], 54321);
        std::array<char, 65536> buffer{};
        std::cout << "B 转发端已就绪，监听 UDP :12345 -> " << argv[1] << ":54321" << std::endl;
        do {
            sockaddr_in source{};
            socklen_t length = sizeof(source);
            //recvfrom等待消息
            auto received = recvfrom(socket_fd.get(), buffer.data(), buffer.size(), 0,
                                     reinterpret_cast<sockaddr*>(&source), &length);
            check_system(received < 0, "接收 UDP 数据报（recvfrom）失败");
            std::string message(buffer.data(), static_cast<size_t>(received));
            log_message("B 接收 <- " + ip_string(source.sin_addr.s_addr) + ":"
                        + std::to_string(ntohs(source.sin_port)), message);
            //根据返回的字节数，把原消息发到C的54321端口
            send_udp(socket_fd.get(), target, buffer.data(), static_cast<size_t>(received));
            log_message("B 转发 -> " + std::string(argv[1]) + ":54321", message);
        } while (argc != 3);
    } catch (const std::exception& error) {
        std::cerr << "错误：" << error.what() << '\n';
        return 1;
    }
}
