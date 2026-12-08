#!/usr/bin/env bash
# WSL2/Linux 验收环境：只创建实验专用命名空间和其中的 veth/网桥。
#自动搭建与现有路由文件一致的网卡、IP、MAC 和虚拟交换机
set -Eeuo pipefail
umask 077

STATE_FILE=/run/cs-internet-lab3.namespaces

usage() {
    echo "用法：sudo bash ./wsl_lab.sh {lan|subnet|show|clean}"
    echo "  lan     搭建 A～E 共用一个局域网的环境，用于验收内容 1～4"
    echo "  subnet  搭建 A、B、C 跨两个子网的环境，用于验收内容 5～6"
    echo "  show    显示实验环境中的网卡、IP 和 MAC"
    echo "  clean   停止实验程序后清理实验网络"
}

valid_name() {
    case "$1" in
        lab3-[ABCDE]|lab3-SW|lab3-LEFT|lab3-RIGHT) return 0 ;;
        *) echo "状态文件中存在无效的网络命名空间：$1" >&2; return 1 ;;
    esac
}

clean() {
    if [[ ! -f "$STATE_FILE" ]]; then
        echo "当前没有需要清理的实验三网络环境。"
        return 0
    fi
    local ns pids busy=0
    while IFS= read -r ns; do
        valid_name "$ns"
        [[ -e "/run/netns/$ns" ]] || continue
        pids=$(ip netns pids "$ns")
        if [[ -n "$pids" ]]; then
            echo "$ns 中仍有运行中的程序，进程号如下：" >&2
            echo "$pids" >&2
            busy=1
        fi
    done < "$STATE_FILE"
    if (( busy )); then
        echo "请先在对应终端按 Ctrl+C 停止程序，然后重试。" >&2
        return 1
    fi
    while IFS= read -r ns; do
        [[ ! -e "/run/netns/$ns" ]] || ip netns delete "$ns"
    done < "$STATE_FILE"
    rm -f -- "$STATE_FILE"
    echo "实验三网络环境已清理。"
}

show() {
    if [[ ! -f "$STATE_FILE" ]]; then
        echo "当前没有实验网络环境，请先运行 lan 或 subnet。"
        return 0
    fi
    local ns
    while IFS= read -r ns; do
        valid_name "$ns"
        echo "===== $ns ====="
        ip -n "$ns" -br address show
        ip -n "$ns" -br link show
    done < "$STATE_FILE"
}

add_namespace() {
    local ns=$1
    ip netns add "$ns"
    echo "$ns" >> "$STATE_FILE"
    ip -n "$ns" link set lo up
    # 仅修改新命名空间中的内核设置，不修改 WSL 默认网络栈。
    ip netns exec "$ns" sysctl -qw net.ipv4.ip_forward=0 \
        net.ipv4.conf.all.rp_filter=0 net.ipv4.conf.default.rp_filter=0
}

add_switch() {
    add_namespace "$1"
    ip -n "$1" link add br0 type bridge
    ip -n "$1" link set br0 up
}

connect() {
    local host=$1 switch=$2 iface=$3 peer=$4 address=$5 mac=$6
    # 在实验主机内部创建整对网卡，避免动到 WSL 默认命名空间里的 eth0。
    ip -n "$host" link add "$iface" type veth peer name "$peer"
    ip -n "$host" link set "$peer" netns "$switch"
    ip -n "$host" link set "$iface" address "$mac"
    ip -n "$host" address add "$address" dev "$iface"
    ip -n "$host" link set "$iface" up
    ip -n "$switch" link set "$peer" master br0
    ip -n "$switch" link set "$peer" up
    # veth 的载波和网桥端口状态会异步生效，确认后再报告环境已就绪。
    local attempt host_state peer_state bridge_state
    for ((attempt = 0; attempt < 50; ++attempt)); do
        host_state=$(ip -n "$host" -o link show dev "$iface")
        peer_state=$(ip -n "$switch" -o link show dev "$peer")
        bridge_state=$(ip netns exec "$switch" cat "/sys/class/net/$peer/brport/state")
        if [[ "$host_state" == *LOWER_UP* && "$peer_state" == *LOWER_UP* && "$bridge_state" == 3 ]]; then
            return 0
        fi
        sleep 0.1
    done
    echo "链路未能就绪：$host/$iface <-> $switch/$peer" >&2
    return 1
}

begin_setup() {
    clean
    local ns
    for ns in lab3-A lab3-B lab3-C lab3-D lab3-E lab3-SW lab3-LEFT lab3-RIGHT; do
        if [[ -e "/run/netns/$ns" ]]; then
            echo "$ns 已存在，但不属于本脚本管理的环境，无法替换。" >&2
            exit 1
        fi
    done
    (set -o noclobber; : > "$STATE_FILE")
    trap 'echo "环境搭建失败，正在清理未完成的实验网络。" >&2; trap - ERR; clean; exit 1' ERR
}

setup_lan() {
    begin_setup
    add_switch lab3-SW
    local letter index=1 mac
    for letter in A B C D E; do
        add_namespace "lab3-$letter"
        printf -v mac '02:00:00:00:00:%02x' "$index"
        connect "lab3-$letter" lab3-SW eth0 "port$letter" "192.168.1.$index/24" "$mac"
        index=$((index + 1))
    done
    trap - ERR
    echo "局域网已就绪：A(.1) -> B(.2) -> C(.3) -> D(.4) -> E(.5)"
    echo "五台实验主机连接同一个虚拟交换机，C++ 程序从路由表生成转发表，再按转发表决定下一跳。"
    show
}

setup_subnet() {
    begin_setup
    add_switch lab3-LEFT
    add_switch lab3-RIGHT
    local letter
    for letter in A B C; do add_namespace "lab3-$letter"; done
    connect lab3-A lab3-LEFT eth0 portA 192.0.2.1/24 [已隐去]
    connect lab3-B lab3-LEFT eth0 portB0 192.0.2.2/24 [已隐去]
    connect lab3-B lab3-RIGHT eth1 portB1 192.0.2.3/24 [已隐去]
    connect lab3-C lab3-RIGHT eth0 portC 192.0.2.4/24 [已隐去]
    trap - ERR
    echo "双子网已就绪：A(192.0.2.1) -- B(192.0.2.2 / 192.0.2.3) -- C(192.0.2.4)"
    show
}

if (( $# != 1 )); then usage; exit 1; fi
case "$1" in lan|subnet|show|clean) ;; *) usage; exit 1 ;; esac
if (( EUID != 0 )); then echo "请使用 sudo 运行：sudo bash ./wsl_lab.sh $1" >&2; exit 1; fi
for tool in ip sysctl; do
    command -v "$tool" >/dev/null || { echo "缺少必要命令：$tool" >&2; exit 1; }
done
case "$1" in
    lan) setup_lan ;;
    subnet) setup_subnet ;;
    show) show ;;
    clean) clean ;;
esac
