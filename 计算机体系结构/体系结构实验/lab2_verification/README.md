# 实验二运行与验证

设计说明见相邻 `cpu_lab2/README.md`。源程序依据 [当前实验二网页](https://hit-coa.gitlab.io/hit-coa-la32r-lab/fu/labs/lab2_2025.html) 的四组 LA32R 程序。

## 直接运行

在 `[已隐去]\Desktop\verilog_lab` 打开 PowerShell：

```powershell
.\lab2_verification\run_sim.ps1
```

输出末尾应显示 `ALL TESTS PASSED`。原始日志为 `results/lab2_prediction.log`，CSV 为 `results/lab2_prediction.csv`。

运行顺序为 0、1、2、3、额外定向测试、3、2、1、0。重复测试会重新复位 CPU/预测器，但不重新初始化数据 RAM，以检查多次运行间的正确性。

关闭预测的对照实验：

```powershell
.\lab2_verification\run_sim.ps1 -Baseline
```

该模式仅检查功能，不要求通过周期限制。其 `PASS` 表示功能 Trace 正确，不表示性能达标。正式提交不定义 `DISABLE_BP`。

## 在 Vivado 中打开

打开 `lab2_verification/vivado/lab2_sim.xpr`，点击 Run Behavioral Simulation。它是完整四用例加定向测试的独立仿真工程，设计顶层 `cpu`，仿真顶层 `tb_lab2`。

也可用已验证的批处理入口，它会重新放置仿真所需的数据文件并检查成功标志：

```powershell
& 'C:\Xilinx\Vivado\2019.2\bin\vivado.bat' -mode batch -source .\lab2_verification\run_project.tcl
```

如果移动工作区或清除了仿真目录，先重建工程（会覆盖独立仿真工程配置）：

```powershell
& 'C:\Xilinx\Vivado\2019.2\bin\vivado.bat' -mode batch -source .\lab2_verification\create_project.tcl
```

## 验证覆盖

- `prepare_tests.py` 从保存在本地的课程网页提取机器码和 128 个原始数据，扩展为 512 字 RAM。不会按测试 PC 在 CPU 内硬编码任何行为。
- 独立的顺序 ISA 模型生成每一次寄存器写回和存储写入的期望值。前三组还与原课程 `cpu_ans*.coe` 完全交叉核对。
- XSim 驱动与课程 SoC 相同的一拍同步 SRAM 读接口，逐条比较 PC、寄存器编号、写回数据；逐次比较所有 store 的地址和数据。
- 排序用例包含 7608 次寄存器写回和 988 次存储写入，并比较最终全部 512 字内存。每次测试也检查原始 128 字数据没有被破坏。
- 定向用例检查正/负偏移、BEQ/BNE 两个方向、load→branch、错误路径 store、BL/JIRL 返回以及同一 JIRL 的目标改变。
- CPU 综合脚本 `check_synthesis.tcl` 面向 `xc7a200tfbg676-2`。报告保存在 `results`；综合阶段时序只是早期估计，不能代替整机布局布线和上板测试。

## 原课程工程

`fu_env/coa/lab2/lab2.xpr` 已加入 `cpu_lab2` 的源码，并从原始 `.coe` 重新生成指令、答案、数据存储器 IP 输出，解决旧 `.mif` 与 `.coe` 不一致的问题。原工程文件备份为 `lab2.xpr.before_cpu_lab2.bak`。

课程提供的检查器、测试程序 `.coe`、SoC RTL、约束没有改写；`tb.v` 仅在批处理过程中选择用例，结束后恢复原内容。原工程仅包含 0/1/2 三组测试，不能把 TESTID=3 当成第四组测试；完整第四组在本独立仿真工程验证。

已在原课程工程中实际运行 0/1/2，均输出 `Accepted`，周期分别为 516、1320、1278，与独立环境一致。日志为 `results/course_case0.log`、`course_case1.log`、`course_case2.log`，合并日志为 `course_simulation.log`。

重新运行课程原环境三组用例：

```powershell
& 'C:\Xilinx\Vivado\2019.2\bin\vivado.bat' -mode batch -source .\lab2_verification\run_course_tests.tcl
```

首次重新接入/生成内存 IP 可运行 `integrate_course.tcl`。原课程工程中的 LCD 与管理 CPU 自定义 IP 仓库不在工作区，现有仿真输出可以运行；是否能重新生成完整整机比特流仍需配齐这些原始 IP。
