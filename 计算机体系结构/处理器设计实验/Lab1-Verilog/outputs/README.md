# Lab1 硬件描述语言基础

本目录包含实验一的设计源码、测试平台、仿真波形图与实验报告。

## 文件说明

```text
outputs/
  src/
    mux_2_1.v        # 2 位 2 路多路选择器
    counter.v        # 4 位独热码节拍发生器
  tb/
    mux_2_1_tb.v     # MUX 穷举测试平台，32 个用例
    counter_tb.v     # 节拍发生器测试平台
  images/
    mux_waveform.png      # MUX 仿真波形
    counter_waveform.png  # 节拍发生器仿真波形
  sim/
    mux_2_1_tb.vcd        # MUX 仿真 VCD 波形
    counter_tb.vcd        # 节拍发生器仿真 VCD 波形
  lab1_report.md     # 实验报告
  README.md
```

## 在 Vivado 中运行

1. 新建 RTL Project。
2. Design Sources 添加 `src/mux_2_1.v` 和 `src/counter.v`。
3. Simulation Sources 添加 `tb/mux_2_1_tb.v` 和 `tb/counter_tb.v`。
4. 分别以 `mux_2_1_tb`、`counter_tb` 为仿真顶层执行 Behavioral Simulation。
5. 在 Waveform 窗口添加观察信号并运行，查看测试输出。

## 使用 Icarus Verilog 命令行运行

以下命令在项目根目录执行：

```powershell
iverilog -s mux_2_1_tb -o mux_sim outputs/src/mux_2_1.v outputs/tb/mux_2_1_tb.v
vvp mux_sim

iverilog -s counter_tb -o counter_sim outputs/src/counter.v outputs/tb/counter_tb.v
vvp counter_sim
```

预期输出：

```text
MUX test PASS, 32/32 cases passed.
Counter test PASS, one-hot sequence and reset verified.
```

## VS Code 环境

VS Code 已配置 Verilog-HDL/SystemVerilog 插件、Icarus Verilog 和 GTKWave。
具体配置和使用方法见 `vscode_verilog_setup.md`。

当前工程已用 Icarus Verilog 实际执行两个测试平台：

```text
MUX test PASS, 32/32 cases passed.
Counter test PASS, one-hot sequence and reset verified.
```

本机未安装 Vivado，因此 Linter 暂时配置为 `iverilog`；安装 Vivado 后可按实验文档切换到 `xvlog`。
