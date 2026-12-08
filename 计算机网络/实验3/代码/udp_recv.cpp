#include "common.h"
#include <array>

// 内容 1、2：C 监听 54321；默认持续接收，--once 收到一条后退出。
int main(int argc, char* argv[]) {
    try {
        if (argc > 2 || (argc == 2 && std::string(argv[1]) != "--once")) {
            std::cerr << "用法：./udp_recv [--once]\n";
            return 1;
        }
        Socket socket_fd(socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP));
        //C绑54321端口
        bind_udp(socket_fd.get(), 54321);
        std::array<char, 65536> buffer{};
        std::cout << "C 接收端已就绪，监听 UDP :54321" << std::endl;
        do {
            sockaddr_in source{};
            socklen_t length = sizeof(source);
            //接收并输出消息
            auto received = recvfrom(socket_fd.get(), buffer.data(), buffer.size(), 0,
                                     reinterpret_cast<sockaddr*>(&source), &length);
            check_system(received < 0, "接收 UDP 数据报（recvfrom）失败");
            log_message("C 接收 <- " + ip_string(source.sin_addr.s_addr) + ":"
                        + std::to_string(ntohs(source.sin_port)),
                        std::string(buffer.data(), static_cast<size_t>(received)));
        } while (argc != 2);
    } catch (const std::exception& error) {
        std::cerr << "错误：" << error.what() << '\n';
        return 1;
    }
}
