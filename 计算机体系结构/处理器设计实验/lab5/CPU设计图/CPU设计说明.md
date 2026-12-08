# LA32R 12 指令单周期 CPU 设计说明

## 1. 设计选择

采用单周期、哈佛结构数据通路：指令 SRAM 与数据 SRAM 分离，二者均按实验环境要求异步读；数据 SRAM 在时钟上升沿同步写。每个周期完成取指、译码、读寄存器、执行/访存和写回，周期末同时更新 PC 和寄存器堆。

支持指令：`add.w`、`sub.w`、`xor`、`mul.w`、`slli.w`、`slti`、`addi.w`、`ori`、`ld.w`、`st.w`、`b`、`bne`。

## 2. 核心数据通路

1. `pc` 输出到 `inst_sram_addr`，异步取得 `inst_sram_rdata`。
2. 控制器识别指令，生成寄存器地址、立即数选择、执行操作、访存、写回和分支控制信号。
3. 寄存器堆异步读取 `rj` 和第二源寄存器。`st.w`、`bne` 的第二源为 `rd`，其余寄存器型指令的第二源为 `rk`。
4. 执行单元完成七类运算；`ld.w`/`st.w` 也用 ADD 计算有效地址。
5. `ld.w` 从数据 SRAM 读回，其他写寄存器指令选 ALU 结果写回。
6. `b` 恒跳转；`bne` 在 `rj_value != rkd_value` 时跳转。目标地址以当前 `pc` 为基址，不是 `pc+4`。

## 3. 建议控制信号

| 信号 | 位宽 | 含义 |
|---|---:|---|
| `exec_op` | 7 | one-hot 执行操作 `{OR, SLT, SLL, MUL, XOR, SUB, ADD}` |
| `imm_sel` | 3 | `SI12`、`UI12`、`UI5`、`OFFS16`、`OFFS26` 五选一 |
| `src2_is_imm` | 1 | ALU 第二操作数选择：0=`rkd_value`，1=`imm32` |
| `src_reg_is_rd` | 1 | 第二读地址选择：0=`rk`，1=`rd`；`st.w`/`bne` 置 1 |
| `gr_we` | 1 | 当前指令在体系结构上写通用寄存器 |
| `res_from_mem` | 1 | 写回数据选择：0=ALU，1=数据 SRAM；仅 `ld.w` 置 1 |
| `mem_en` | 1 | 当前指令访问数据 SRAM；`ld.w`/`st.w` 置 1 |
| `mem_we` | 1 | 当前指令写数据 SRAM；仅 `st.w` 置 1 |
| `br_type` | 2 | `00`=非分支，`01`=`b`，`10`=`bne` |
| `valid` | 1 | 复位结束后 CPU 工作有效，用于屏蔽复位期间的 SRAM 和写回副作用 |

## 4. 指令控制表

| 指令 | `exec_op` | 立即数 | ALU src2 | 第二读口 | `gr_we` | 写回 | 访存 | 分支 |
|---|---|---|---|---|---:|---|---|---|
| `add.w` | ADD | — | 寄存器 | `rk` | 1 | ALU | — | — |
| `sub.w` | SUB | — | 寄存器 | `rk` | 1 | ALU | — | — |
| `xor` | XOR | — | 寄存器 | `rk` | 1 | ALU | — | — |
| `mul.w` | MUL | — | 寄存器 | `rk` | 1 | ALU | — | — |
| `slli.w` | SLL | UI5 | 立即数 | 无关 | 1 | ALU | — | — |
| `slti` | SLT | SI12 | 立即数 | 无关 | 1 | ALU | — | — |
| `addi.w` | ADD | SI12 | 立即数 | 无关 | 1 | ALU | — | — |
| `ori` | OR | UI12 | 立即数 | 无关 | 1 | ALU | — | — |
| `ld.w` | ADD | SI12 | 立即数 | 无关 | 1 | SRAM | 读 | — |
| `st.w` | ADD | SI12 | 立即数 | `rd` | 0 | — | 写 | — |
| `b` | — | OFFS26 | — | 无关 | 0 | — | — | 无条件 |
| `bne` | — | OFFS16 | — | `rd` | 0 | — | — | 不等 |

## 5. 立即数生成

```text
SI12   = {{20{inst[21]}}, inst[21:10]}
UI12   = {20'b0, inst[21:10]}
UI5    = {27'b0, inst[14:10]}
OFFS16 = {{14{inst[25]}}, inst[25:10], 2'b0}
OFFS26 = {{4{inst[9]}}, inst[9:0], inst[25:10], 2'b0}
```

## 6. 关键组合关系

```text
rkd_addr          = src_reg_is_rd ? rd : rk
alu_src1          = rj_value
alu_src2          = src2_is_imm ? imm32 : rkd_value
br_taken          = (br_type == B) || ((br_type == BNE) && (rj_value != rkd_value))
seq_pc            = pc + 32'd4
br_target         = pc + imm32
nextpc            = br_taken ? br_target : seq_pc
wb_data           = res_from_mem ? data_sram_rdata : alu_result
rf_we             = valid && gr_we && (|rd)
inst_sram_en      = valid
inst_sram_addr    = pc
data_sram_en      = valid && mem_en
data_sram_wen     = {4{valid && mem_we}}
data_sram_addr    = alu_result
data_sram_wdata   = rkd_value
debug_wb_pc       = pc
debug_wb_rf_wen   = rf_we
debug_wb_rf_wnum  = rd
debug_wb_rf_wdata = wb_data
```

## 7. 顶层接口

| 方向 | 信号 | 位宽 | 功能 |
|---|---|---:|---|
| 输入 | `clk` | 1 | 时钟，上升沿有效 |
| 输入 | `resetn` | 1 | 低有效复位 |
| 输出 | `inst_sram_en` | 1 | 指令 SRAM 读使能 |
| 输出 | `inst_sram_addr` | 32 | 指令地址 |
| 输入 | `inst_sram_rdata` | 32 | 指令数据 |
| 输出 | `data_sram_en` | 1 | 数据 SRAM 读/写使能 |
| 输出 | `data_sram_wen` | 4 | 字节写使能；整字写为 `4'b1111` |
| 输出 | `data_sram_addr` | 32 | 数据访存地址 |
| 输出 | `data_sram_wdata` | 32 | 存数数据 |
| 输入 | `data_sram_rdata` | 32 | 取数数据 |
| 输出 | `debug_wb_pc` | 32 | 当前写回指令的 PC |
| 输出 | `debug_wb_rf_wen` | 1 | 写回有效；每条写回指令恰好一拍 |
| 输出 | `debug_wb_rf_wnum` | 5 | 写回寄存器号 |
| 输出 | `debug_wb_rf_wdata` | 32 | 写回数据 |

## 8. 时序与复位注意事项

- 所有内部寄存器只在 `posedge clk` 更新，不使用下降沿时序逻辑。
- 按实验指导的单周期模板，可把 `pc` 复位为 `32'hffff_fffc`，使复位撤销后的第一次有效执行位于 `0x0000_0000`。
- 寄存器堆不必整体复位，但 `r0` 必须恒为零。
- `debug_wb_rf_wen` 在复位后必须是确定值；写 `r0` 时必须为 0。
- `data_sram_wen` 读时为 `4'b0000`，`st.w` 整字写时为 `4'b1111`。

## 9. 亿图图示打开方法

亿图图示（EdrawMax）选择“文件 → 导入 → SVG”，导入 `CPU总体数据通路.svg` 或 `CPU功能模块接口图.svg`。SVG 是矢量格式，可无损缩放；导入后可在亿图中继续添加批注或另存为 `.eddx`。

## 10. 依据

- 实验指导书 Lab4：<https://hit-coa.gitlab.io/hit-cdp-la32r-lab/fu/testcase/lab4.html>
- Lab3.9 单周期 CPU 提示：<https://hit-coa.gitlab.io/hit-cdp-la32r-lab/fu/testcase/lab3_9.html>
