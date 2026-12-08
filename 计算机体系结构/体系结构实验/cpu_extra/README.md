# 附加实验 EX1 / EX2 共用 CPU

本目录提供同一套可综合 RTL，用于 EX1 功能验证和 EX2 性能优化。原 cpu_lab1、cpu_lab2、cpu_lab3、fu_env 未修改。

## 当前交付状态

- 已完成：CPU RTL、22 条要求指令、类 SRAM 双端口、debug 写回接口、可关闭的指令缓存、独立 ISA 模型、整核随机延迟回归、取指定向测试、Vivado 2019.2 CPU 综合。
- 已进一步完成：板级 SoC 集成、官方监控程序交互仿真、整机布局布线及时序收敛、可上传的 bit 文件。成品见 ../extra_submission/output/EX1_EX2_50MHz_9600.bit。
- 尚未完成：课程平台的远程三级评测和官方全规模性能评分。本地验证记录不能当成远程通过成绩。
- 用户指出的 fu_env/cdp/lab4 是 LCD 检查器工程，其 soc_top 不暴露 BaseRAM/ExtRAM/UART。
- extra_board_reference 是从竞赛官方公开仓库获取的基础演示工程（legacy_la 分支，提交 154bb38985c47d03e0c0fa2d2370680026679522），用于参考板卡引脚。它没有课程所提供的 interconnect/CPU 连接，不是可直接提交的附加实验成品。

指导书：
- EX1：https://hit-coa.gitlab.io/hit-coa-la32r-lab/fu/labs/lab-extra2_2025.html
- EX2：https://hit-coa.gitlab.io/hit-coa-la32r-lab/fu/labs/lab-extra3_2025.html
- 课程模板：https://gitee.com/xpg_0/remote_fpga_template/releases/tag/v1.0 （本次访问受限）

## 源码

仅需 mycpu_top.v 和 extra_fetch.v，无自建 IP。顶层名称及所有端口与指导书一致。ICACHE_ENABLE 默认 1；改为 0 可得到相同 ISA/接口的无缓存基线。

支持 addi.w、add.w、sub.w、lu12i.w、pcaddu12i、or、ori、andi、and、xor、srli.w、slli.w、jirl、b、beq、bne、bl、st.w、ld.w、st.b、ld.b、mul.w；另保留课程早期的 slti。不是完整 LA32R 实现，无例外、中断、MMU、AXI 或其他未列出指令支持；测试程序应仅使用上述指令及对齐的字访存。

## 实现说明

采用可停顿的取指、译码执行、访存、写回四个阶段。没有直接套用旧 CPU 的固定延迟 SRAM 逻辑，也不声称仍是原来的五级流水线。外部存储器延迟由握手决定，任何阶段都不会因假定固定返回时间而提前使用数据。

- 复位低有效、同步采样，复位后首条 PC 为 0x80000000。r0 恒读 0，禁止写入；其他通用寄存器保持 ISA 的未初始化语义，软件需自行初始化。
- MEM/WB 对执行操作数前递，较新的 MEM 优先。载入未返回时保持消费者，返回当周期可前递。分支、store 数据、jirl 源操作数均使用前递值。
- 每端口至多一个未完成请求。req/addr_ok 只计一次；地址接收后撤销 req，等待 data_ok。支持地址与数据同周期响应。store 也等待完成响应，后续访存不会越过它，适用于串口 MMIO。
- 取指请求发出后若分支重定向，继续完成该事务并标记作废；返回数据既不执行，也不进入缓存。地址尚未接收的请求也采用相同排空策略。返回数据在执行级阻塞时单独保留，避免数据丢失。
- st.b 使用有效地址低两位生成 wstrb，低字节复制到四个 lane；ld.b 按地址选择返回字中的 byte 并符号扩展。byte 的 size=00，word 的 size=10，不清零地址低两位。
- bl 固定写 r1=PC+4，jirl 写 rd=PC+4；跳转均无延迟槽。立即数逻辑指令零扩展，算术/访存偏移符号扩展。
- debug_wb_rf_we 为 4 位，真实有效且目的非 r0 的写回输出 1111；空泡、store、普通分支和复位输出 0000。

## EX2 缓存

1 KiB 数据容量，256 项直接映射，每项一条 32 位指令，完整地址 tag。数据/tag 使用分布式 RAM；不依赖 AXI、不需要外部 burst 支持。仅缓存 0x80000000～0x807fffff（BaseRAM/ExtRAM）；其他地址不缓存。

每个在途 store 都对对应索引执行保守失效，并阻止同索引的在途取指回填。这样串口下载程序引起的 CPU store 不会留下旧缓存行。缓存复位清除 valid。没有实现 ibar，也不保证无软件同步的任意自修改代码；若未来添加 DMA，需要相应增加外部失效机制。

性能优化选择缓存，不进行未经板级验证的超频。50MHz 是综合评估约束；是否满足整机频率仍须以实际 SoC 布局布线报告为准。

## 本地验证

在工作区根目录执行：

```powershell
.\extra_verification\run_all.ps1
```

运行需要 Vivado 2019.2，默认路径 C:\Xilinx\Vivado\2019.2\bin，可通过 -VivadoBin 指定。已附生成好的 hex，无需 Python 即可回归。generate.py 是独立 ISA 执行模型，重生成数据需使用可用的 Python 3 解释器。

- 420 个静态指令，包括 200 次循环、350 条固定随机种子的指令、所有 22 条指令、乘法依赖、四个 byte lane、负数 ld.b、零扩展、负向分支、链接/返回、错误路径 store 和串口地址 byte store。
- 每次完整运行比对 772 次真实寄存器写回、78 次访存请求的地址/方向/size/wstrb；store 另比对数据。随机程序在执行前显式初始化使用的寄存器。
- 有/无缓存各测三组独立随机握手种子，以及同周期响应。每组先在执行中复位，再完整重放两次。
- 取指单元额外测试未接收/已接收请求上的重定向、响应缓冲、缓存命中与失效、MMIO 不缓存和在途复位。
- 验证日志与综合报告见 extra_verification/results。

本地循环混合程序示例（随机延迟 seed=1，第一次完整重放；包括结束后的 30 个检查周期）：无缓存 9806 周期，缓存 4759 周期，减少约 51.5%。它只说明该工作负载的优化效果，不代表官方性能分数；两种配置消费的外部请求数不同，所以随机延迟序列也不同。

CPU 综合（xc7a200tfbg676-2）：1680 LUT、605 寄存器、3 DSP、0 BRAM；0 错误、0 严重警告。20ns 内部时钟约束下综合 WNS=+5.504ns。未设置板级输入输出延迟，不能据此认定整机时序通过。综合脚本：

```powershell
C:\Xilinx\Vivado\2019.2\bin\vivado.bat -mode batch -source extra_verification/synth.tcl
```

## 当前板级成品入口

现已基于用户提供的 2026 官方基础提交模板补齐 SoC，位于 ../extra_submission。请使用该目录的 build.ps1 和 README.md；旧 integrate.tcl 仅为原课程预集成模板保留，不用于新成品工程。

## 原课程模板的备用接入方法

取得课程 EX1 的模板后，先复制一份工程，再执行：

```powershell
C:\Xilinx\Vivado\2019.2\bin\vivado.bat -mode batch -source cpu_extra/integrate.tcl -tclargs "课程模板副本\thinpad_top.xpr" build
```

脚本要求 thinpad_top 中已经存在 mycpu_top 实例，替换占位 CPU、加入两份 RTL，再启动实现。它会拒绝 LCD 工程和未连接 CPU 的原始外设演示模板。此脚本尚未对课程模板执行；如果占位模块布局与假设不同，应先检查并调整文件集合。

完成后检查整机时序、约束和 bit 生成，再上传远程平台验证三级评测与性能测试。远程平台返回的实际日志才是 EX1/EX2 最终验收依据。

## 中文源码阅读入口

两份 RTL 已补充中文分段注释。流水级寄存器、每拍的更新条件、前递、访存握手、分支排空和缓存状态机的完整说明见 [代码逐段讲解](代码逐段讲解.md)。本版为四阶段实现，译码与执行合并；若验收要求保留原五级结构，需要继续修改实现，不能仅凭注释宣称五级。
