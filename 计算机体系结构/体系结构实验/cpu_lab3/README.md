# 实验三：两级流水指令 Cache

本实现对应 [HIT 2025 实验三指导书](https://hit-coa.gitlab.io/hit-coa-la32r-lab/fu/labs/lab3_2025.html)。使用规定的 `cache` 接口，已经接入当前工作区课程原始工程，通过 Vivado 2019.2 / XSim 的官方自动测试。

## 使用哪个文件

提交源码使用本目录 **`cache.v`**。它包含 `cache`、`lab3_cache_way`、`lab3_cache_ram` 三个模块，无其他用户源码依赖，无须手动新建 IP。

打开工作区的 **`fu_env/coa/lab3/lab3.xpr`**，源码已添加；仿真顶层为 `tb`，设计顶层为 `soc_top`。运行 Behavioral Simulation，再点击 Run All，等待控制台输出 `Accepted` 与 `You have done well!`。仿真运行至约 1.221455 ms 自动结束，实际耗时取决于电脑。

不要把其他实验或 `HIT-COA-Lab-master/lab3/full-task/cache.v` 同时加入该工程，否则会出现同名 `cache` 模块。实验三独立测试 Cache，不需要添加实验二的 CPU。

这里用标准 Verilog 同步 RAM 模板和 `ram_style="block"` 定制 RAM，由 Vivado 推断出实际 Block RAM。综合已经确认生成 **18 个 RAMB18E1**，不是用大批触发器模拟数据存储。有效位单独采用寄存器，允许硬件复位。

## 官方实测结果

原始日志：`../lab3_verification/results/course.log`。

| 指标 | 实测 | 实验要求 |
|---|---:|---:|
| 请求数 | 100011 | 官方完整轨迹 |
| 缺失数 | 438 | — |
| 缺失率 | 0.43795% | ≤ 5% |
| 周期数 | 104384 | — |
| 每请求平均周期 | 1.04373 | ≤ 1.2 |
| 官方判定 | Accepted | 通过 |

官方控制台保留两位小数并截断，显示 `0.43%` 和 `1.04 cycles per request`；上表按整数统计重新计算。不能把每请求平均周期理解为每次 miss 的等待时间。

独立测试通过 **8388 次数据响应核对**：8 种请求字偏移和回环、整行复用、无效路优先、LRU、随机地址、CPU 请求空泡、AXI 地址反压、AXI 数据间歇、再次复位、地址等待期间复位、部分回填期间复位。其主存数据是地址的散列值，并在复位后改变，避免仅利用官方主存“数据等于地址”的特性。额外的热缓存吞吐测试中，2048 个连续命中请求共用 2050 个测试计时周期（含起止开销），稳定区每拍完成一个。

`cache` 单独综合结果：723 LUT、426 个寄存器、18 RAMB18E1、0 DSP、无锁存器。已完成 RTL 仿真和 Cache 综合；未进行整机布局布线、生成比特流或实际开发板下载。综合后的时序报告不代表整机布线后时序签核。

课程压缩包中的两个自定义管理/LCD IP 缺少原开发者的 IP 仓库路径，Vivado 会提示 locked 或仓库不存在；压缩包自带的生成文件足以完成本次仿真。本次没有修改这些模块、IP 参数、checker、测试轨迹或约束。工程添加前的 `.xpr` 备份为 `lab3.xpr.before_cpu_lab3.bak`。

## 实现原理

### 1. 为什么需要指令 Cache

CPU 取指速度高于主存访问速度，而程序通常具有时间局部性（循环中的指令重复执行）和空间局部性（相邻指令连续执行）。Cache 把近期使用的指令以整行形式缓存在片上 RAM 中。命中时直接返回；缺失时才访问主存。

本实验缓存的是只读指令，不涉及脏位、写回、写直达和 CPU 存储请求。替换旧行时可直接覆盖。

### 2. 地址如何拆分

每路 128 行，即 128 组；每行 32 字节，因此：

```text
31                    12 11              5 4          2 1    0
+-----------------------+-----------------+------------+------+
|      tag：20 位        |  index：7 位    | word：3 位 | 字节 |
+-----------------------+-----------------+------------+------+
                         \______offset：5 位_________/
```

- `tag = address[31:12]`：判断这一组里存的究竟是哪一块主存。
- `index = address[11:5]`：选择 128 组中的某一组。
- `word = address[4:2]`：选择行内 8 个 32 位字之一。
- `address[1:0]`：字节偏移，课程规定按字对齐，恒为 0。

数据容量为 `2 路 × 128 组 × 32 字节 = 8192 字节 = 8 KiB`，不包含标签及管理位。两路意味着每个 index 可同时存放两个不同 tag 的内存块。相差 `0x1000` 的地址具有相同 index 和行内偏移，但 tag 不同。

### 3. 每一路存储什么

每路包含一个 `128×20` tag RAM、八个 `128×32` data bank，以及 128 个 valid 寄存器。

八个 bank 分别保存行内第 0～7 个字。查询时同时读出八个 bank，再根据 word 选择一个字；回填时每次只写一个 bank。tag 与 data 都使用同步 Block RAM，读出延迟为一个时钟。

valid 表示整行内容是否有效。复位时只需将所有 valid 清零，不需要将大量 tag/data 存储单元清零。RAM 的未初始化输出即使为 X，也不会在 valid=0 时作为命中数据返回。

### 4. 两级流水为什么能够每拍返回

第一级使用当前 CPU 地址进行 RAM 查询，并锁存请求地址和 valid；第二级使用 RAM 输出进行 tag 比较和数据选择。

```verilog
hit0 = rd_valid0 && (rd_tag0 == req_addr[31:12]);
hit1 = rd_valid1 && (rd_tag1 == req_addr[31:12]);
hit  = hit0 || hit1;
```

命中时，本周期既返回上一请求，又允许下一请求进入 RAM：

| 周期 | 第一级：地址握手/同步 RAM 查询 | 第二级：比较/数据响应 |
|---|---|---|
| T0 | A | 空 |
| T1 | B | A |
| T2 | C | B |
| T3 | D | C |

单个请求经过两个流水阶段；流水线填满后，吞吐量为每周期一个请求。这里的“第一拍”和“第二拍”按时钟采样边沿之间的阶段理解，地址握手后的下一个采样沿即可完成命中响应。

关键的接收条件是：

```verilog
cache_addr_ok = resetn &&
    (state == IDLE || (state == LOOKUP && hit));
```

若 LOOKUP 缺失，则当拍停止接受下一请求，当前请求保留在 `req_addr`，直到回填完成。因此不会丢掉已接受的请求，也不会把 CPU 后续地址误当成本次 miss 地址。

### 5. 类 SRAM 接口如何握手

- 仅当上升沿 `cpu_req && cache_addr_ok` 时，Cache 才接受并保存地址。
- 上升沿 `cache_data_ok` 表示返回一个有效的 `cache_rdata`。
- 地址接受和数据返回是不同事件，可以同时针对两个不同请求发生。
- CPU 没有数据 ready 信号，默认始终能接收返回值。

没有新请求时不重复返回旧数据；复位时所有响应有效信号被禁止。

### 6. 四个状态分别做什么

| 状态 | 行为 | 下一状态 |
|---|---|---|
| IDLE | 等待 CPU 请求，接受时发起同步 RAM 查询 | 接受请求 → LOOKUP |
| LOOKUP | 比较 tag，命中则返回；缺失则选替换路 | 命中且有下一请求 → LOOKUP；命中且无下一请求 → IDLE；缺失 → MISS |
| MISS | 置 `arvalid`，稳定提供缺失请求地址 | 地址握手 → REFILL |
| REFILL | 置 `rready`，逐拍接收并写入八个 bank | 最后一拍握手 → IDLE |

MISS 状态不等待 `arready` 才置 `arvalid`，从而避免双方互相等待。`arvalid=1` 而 `arready=0` 时，地址和 ID 保持稳定。

REFILL 仅在 `rvalid && rready` 时递增计数器和写 RAM。`rvalid=0` 的等待周期不会误计数；只有最后一拍成功握手时才提交新 tag 和 valid。

### 7. AXI WRAP、请求字优先和尽早重启动

课程已固定 `arlen=7`（8 拍）、`arsize=2`（每拍 4 字节）、`arburst=WRAP`（32 字节边界内回环）。本实现令 `araddr=req_addr`，从 CPU 真正需要的字开始读取。

例如请求地址为 `0x10000014`，主存返回的地址顺序是：

```text
0x14 → 0x18 → 0x1C → 0x00 → 0x04 → 0x08 → 0x0C → 0x10
```

以上均为同一 `0x10000000` 行内的偏移。对应 bank 顺序是 `5,6,7,0,1,2,3,4`，实现公式为：

```verilog
refill_bank = req_addr[4:2] + refill_count; // 3 位结果自然模 8
```

第一拍就是所需字，因此第一次 R 握手时直接返回 CPU，后续 7 拍继续填满行，即请求字优先与尽早重启动。本实现仍是阻塞 Cache：剩余回填期间不接受下一请求，直至整行完成。这样控制简单，官方性能已达标。

不能直接把第 k 个返回字写入 bank k，否则起始偏移非零时整行会错位。也不能因为第一拍已返回 CPU，就停止接收其余 7 拍或提前宣告整行有效。

### 8. 两路 LRU 如何实现

每组只需一个 LRU 位，指向“下一次应该替换哪一路”。命中 way0 后设为 1，命中 way1 后设为 0。缺失时先使用无效路；两路都有效时替换 LRU 所指的路。回填完成后，新行视作最近使用，因此 LRU 指向另一路。

例：同组依次访问 A、B、A、C。A 和 B 先占用两路；第二次访问 A 后，B 成为最近最少使用；C 到来时替换 B，保留 A。两路场景下这是真正的 LRU，不是近似 LRU。

### 9. 哪些波形适合讲解和截图

在 `tb.soc.your_cache` 观察 `state`、`req_addr`、`hit0`、`hit1`、`victim`、`refill_count`、`refill_bank`，同时观察 CPU 和 AXI 两侧接口。

1. 连续命中：`cache_addr_ok` 与 `cache_data_ok` 连续为 1，数据每拍变化。
2. 首次缺失：LOOKUP → MISS → REFILL → IDLE，CPU 地址接收暂停。
3. 回环回填：`refill_bank` 从请求偏移起递增并回到 0。
4. 第一个 R 握手时返回请求字，之后继续接收剩余数据。
5. 同组第三块进入时，`victim` 按无效优先/LRU 选择。

## 文件与复现

| 路径（相对本目录） | 作用 |
|---|---|
| `cache.v` | 可提交的全部设计源码 |
| `../fu_env/coa/lab3/lab3.xpr` | 已接入源码的课程工程 |
| `../lab3_verification/integrate_course.tcl` | 接入并运行官方测试 |
| `../lab3_verification/tb_cache.sv` | 独立功能、协议、吞吐和复位测试 |
| `../lab3_verification/run_unit.ps1` | 一键运行独立 XSim 测试 |
| `../lab3_verification/check_synthesis.tcl` | 单独综合 Cache |
| `../lab3_verification/results/` | 官方/独立测试日志、综合资源及检查点 |

在 `lab3_verification` 目录下使用 PowerShell：

```powershell
.\run_unit.ps1
& 'C:/Xilinx/Vivado/2019.2/bin/vivado.bat' -mode batch -source integrate_course.tcl
& 'C:/Xilinx/Vivado/2019.2/bin/vivado.bat' -mode batch -source check_synthesis.tcl
```

官方测试的验收依据是 `Accepted` 和日志中的完整计数。单元测试的验收依据是 `ALL TESTS PASSED`；综合的资源依据是 `cache_utilization.rpt`。
