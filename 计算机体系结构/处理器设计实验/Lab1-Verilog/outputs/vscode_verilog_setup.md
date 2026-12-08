# VS Code Verilog 环境说明

## 已安装内容

- VS Code 扩展：`mshr-h.veriloghdl`（Verilog-HDL/SystemVerilog/Bluespec SystemVerilog）
- Icarus Verilog：位于 `.vscode/tools/iverilog/app`
- GTKWave：位于 `.vscode/tools/iverilog/app/gtkwave/bin`

## 已生成的 VS Code 配置

工程根目录下的 `.vscode/` 中已配置：

- `settings.json`：将 Verilog Linter 设置为 `iverilog`，并指向本地工具链
- `tasks.json`：提供 Lab1 的 MUX 和节拍发生器仿真任务
- `extensions.json`：推荐安装 Verilog-HDL 扩展

## 使用方式

1. 用 VS Code 打开本工程目录。
2. 编辑 `.v` 文件时，扩展会自动高亮语法；保存文件时会用 Icarus Verilog 做语法检查。
3. 选择“终端 -> 运行任务...”，运行：
   - `Simulate MUX (Lab1)`
   - `Simulate Counter (Lab1)`
4. 任务会在 `sim/` 下生成 `.vvp` 文件和 VCD 波形文件，例如 `sim/mux_2_1_tb.vcd`。
5. 可以直接打开 `.vcd` 文件，使用扩展内置的波形查看器查看信号；也可以使用 GTKWave：

```powershell
\.vscode\tools\iverilog\app\gtkwave\bin\gtkwave.exe sim\mux_2_1_tb.vcd
```

## Linter 说明

当前 Linter 为 `iverilog`，适合没有安装 Vivado 时使用。
安装 Vivado 后，实验文档推荐将 Linter 切换为 `xvlog`：

```json
{
    "verilog.linting.linter": "xvlog",
    "verilog.linting.path": "C:/Xilinx/Vivado/版本号/bin"
}
```

## 手动命令行运行

```powershell
iverilog -s mux_2_1_tb -o sim/mux_sim.vvp outputs/src/mux_2_1.v outputs/tb/mux_2_1_tb.v
vvp sim/mux_sim.vvp

iverilog -s counter_tb -o sim/counter_sim.vvp outputs/src/counter.v outputs/tb/counter_tb.v
vvp sim/counter_sim.vvp
```
