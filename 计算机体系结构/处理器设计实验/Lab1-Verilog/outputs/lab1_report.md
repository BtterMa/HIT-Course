# Lab1 硬件描述语言基础实验报告

姓名：_  日期：____________

## 1. 实验目的

1. 使用 Verilog 编写 RTL 程序，描述硬件设计。
2. 掌握组合逻辑与时序逻辑的基本编写方法。
3. 使用 Vivado 完成设计、调试和波形仿真。
4. 独立编写测试用例，验证设计功能。

## 2. 实验环境

- Vivado 集成开发环境
- Verilog-2001

## 3. 实验内容与原理

### 3.1 二选一多路选择器

二选一多路选择器根据选择信号 `select` 从两路输入中选择一路输出：

```
out = select ? d1 : d0
```

当 `select = 0` 时输出 `d0`，当 `select = 1` 时输出 `d1`。本实验要求实现 2 位 2 路选择器，即 `d0`、`d1` 和 `out` 均为 2 bit。

接口定义如下：

| 名称 | 宽度 | 方向 | 描述 |
| --- | --- | --- | --- |
| d0 | 2 | IN | 输入数据 |
| d1 | 2 | IN | 输入数据 |
| select | 1 | IN | 选择信号 |
| out | 2 | OUT | 选择结果 |

### 3.2 四位置位节拍发生器

节拍发生器由一个 4 位循环移位寄存器构成，在每个时钟上升沿将最高位移到最低位：

```
T <= {T[0], T[3:1]}
```

复位后输出为 `4'b1000`，之后按以下独热码状态循环：

```
1000 -> 0100 -> 0010 -> 0001 -> 1000 -> ...
```

接口定义如下：

| 名称 | 宽度 | 方向 | 描述 |
| --- | --- | --- | --- |
| clk | 1 | IN | 时钟信号 |
| rst | 1 | IN | 复位，置输出为 1000 |
| T | 4 | OUT | 输出节拍信号 |

## 4. RTL 设计

### 4.1 mux_2_1.v

```verilog
`timescale 1ns / 1ps

// 2-bit, 2-to-1 multiplexer.
module mux_2_1 (
    input  wire [1:0] d0,
    input  wire [1:0] d1,
    input  wire       select,
    output wire [1:0] out
);

    assign out = select ? d1 : d0;

endmodule
```

### 4.2 counter.v

```verilog
`timescale 1ns / 1ps

// 4-bit beat generator based on a one-hot ring shift register.
// State sequence: 1000 -> 0100 -> 0010 -> 0001 -> 1000 -> ...
module counter (
    input  wire       clk,
    input  wire       rst,
    output reg  [3:0] T
);

    always @(posedge clk) begin
        if (rst)
            T <= 4'b1000;
        else
            T <= {T[0], T[3:1]};
    end

endmodule
```

## 5. 测试平台设计

### 5.1 MUX 测试平台

测试平台遍历全部输入组合。`d0` 和 `d1` 各有 4 种取值，`select` 有 2 种取值，共 32 个用例：

```verilog
for (pattern = 0; pattern < 32; pattern = pattern + 1) begin
    d0     = pattern[1:0];
    d1     = pattern[3:2];
    select = pattern[4];
    #10;

    if (out !== (select ? d1 : d0)) begin
        $display("FAIL d0=%02b d1=%02b select=%b out=%02b expected=%02b",
                 d0, d1, select, out, select ? d1 : d0);
        errors = errors + 1;
    end
end
```

部分测试用例：

| 用例 | d0 | d1 | select | 预期 out |
| --- | --- | --- | --- | --- |
| 1 | 10 | 01 | 0 | 10 |
| 2 | 10 | 01 | 1 | 01 |
| 3 | 00 | 11 | 0 | 00 |
| 4 | 00 | 11 | 1 | 11 |
| 5 | 11 | 00 | 0 | 11 |
| 6 | 11 | 00 | 1 | 00 |

### 5.2 节拍发生器测试平台

测试平台验证同步复位功能，并在释放复位后观察一个完整的独热码循环：

```verilog
expected = 4'b0100;
for (cycle = 0; cycle < 4; cycle = cycle + 1) begin
    @(posedge clk);
    #1;
    if (T !== expected) begin
        $display("FAIL cycle %0d: T=%04b expected=%04b", cycle, T, expected);
        errors = errors + 1;
    end
    expected = {expected[0], expected[3:1]};
end
```

预期状态变化：

| 时钟边沿 | T |
| --- | --- |
| 复位后第一个上升沿 | 1000 |
| 释放复位后第 1 个上升沿 | 0100 |
| 释放复位后第 2 个上升沿 | 0010 |
| 释放复位后第 3 个上升沿 | 0001 |
| 释放复位后第 4 个上升沿 | 1000 |

## 6. 仿真结果

### 6.1 MUX 仿真波形

![MUX 仿真波形](images/mux_waveform.png)

图 1 中 `d0 = 2'b10`、`d1 = 2'b01`。当 `select = 0` 时 `out = 10`，当 `select = 1` 时 `out = 01`，符合二选一多路选择器功能。完整测试平台遍历全部 32 种输入组合，测试通过。

### 6.2 节拍发生器仿真波形

![节拍发生器仿真波形](images/counter_waveform.png)

图 2 中 `rst` 高电平期间，在时钟上升沿输出被同步复位为 `1000`；释放 `rst` 后，`T` 按 `0100 -> 0010 -> 0001 -> 1000` 循环，输出始终为独热码。

本机使用 Icarus Verilog 实际运行两个测试平台，控制台输出如下：

```text
MUX test PASS, 32/32 cases passed.
Counter test PASS, one-hot sequence and reset verified.
```

VCD 波形文件位于 `outputs/sim/`，可直接用 GTKWave 或 VS Code 扩展打开查看。

## 7. Vivado 运行过程

1. 打开 Vivado，创建 RTL Project。
2. 在 Add Sources 中选择 `outputs/src/mux_2_1.v` 和 `outputs/src/counter.v` 作为 Design Sources。
3. 在 Add Simulation Sources 中选择 `outputs/tb/mux_2_1_tb.v` 和 `outputs/tb/counter_tb.v`。
4. 对 MUX 仿真：将仿真顶层设置为 `mux_2_1_tb`，点击 Run Behavioral Simulation。
5. 在 Waveform 窗口添加 `d0`、`d1`、`select`、`out`，运行完整仿真后观察波形，并查看 Tcl Console 中的 `MUX test PASS` 输出。
6. 对节拍发生器仿真：将仿真顶层设置为 `counter_tb`，添加 `clk`、`rst`、`T`，观察独热码循环和复位结果，并查看 `Counter test PASS` 输出。
7. 可选：运行 Synthesis，查看综合资源占用。

如果不使用 Vivado，也可以使用 Icarus Verilog 命令行仿真：

```powershell
iverilog -s mux_2_1_tb -o mux_sim outputs/src/mux_2_1.v outputs/tb/mux_2_1_tb.v
vvp mux_sim

iverilog -s counter_tb -o counter_sim outputs/src/counter.v outputs/tb/counter_tb.v
vvp counter_sim
```

## 8. 实验总结

1. MUX 是典型组合逻辑，使用连续赋值 `assign` 即可描述；验证了 `select` 为 0/1 时的数据选择行为。
2. 节拍发生器使用循环移位寄存器实现，状态由 `{T[0], T[3:1]}` 完成循环移位，只占用 4 个触发器。
3. 采用同步复位，复位信号只在时钟上升沿生效，避免异步复位可能带来的时序风险。
4. 自行编写测试平台时，应覆盖边界输入和复位、循环等关键场景，并通过波形与自动比对双重确认功能正确。
