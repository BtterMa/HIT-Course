# 自己运行 Lab1 的步骤

这里不用记命令，照着点菜单就可以运行。

## 先确认打开的是桌面文件夹

VS Code 左上角应该显示：

```text
Lab1-Verilog
```

如果左上角不是这个文件夹，请选择“文件 -> 打开文件夹...”，然后选择：

```text
[已隐去]\Desktop\Lab1-Verilog
```

## 方法一：用菜单运行任务，推荐

1. 点击 VS Code 顶部菜单栏的“终端”。
2. 在下拉菜单里点击“运行任务...”。
3. 在弹出的任务列表里选择：
   - `Simulate MUX (Lab1)`，运行二选一多路选择器
   - 或者 `Simulate Counter (Lab1)`，运行节拍发生器
4. 下方会出现一个终端窗口，等待几秒。
5. 如果看到下面的文字，就表示运行成功：

```text
MUX test PASS, 32/32 cases passed.
Counter test PASS, one-hot sequence and reset verified.
```

两个任务分别运行一次即可。

## 方法二：手动输入命令

如果菜单里找不到任务，可以这样做：

1. 点击顶部菜单栏“终端”，再点击“新建终端”。
2. 在终端里粘贴并运行 MUX：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/run_sim.ps1 -Top mux_2_1_tb outputs/src/mux_2_1.v outputs/tb/mux_2_1_tb.v -Output sim/mux_sim.vvp
```

3. 再粘贴并运行节拍发生器：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/run_sim.ps1 -Top counter_tb outputs/src/counter.v outputs/tb/counter_tb.v -Output sim/counter_sim.vvp
```

4. 每条命令粘贴后按回车键即可。

## 查看波形

运行成功后，在 VS Code 左侧资源管理器中找到：

```text
outputs/sim/mux_2_1_tb.vcd
outputs/sim/counter_tb.vcd
```

双击文件即可看到波形。

也可以打开 Windows 文件资源管理器，进入：

```text
[已隐去]\Desktop\Lab1-Verilog\outputs\sim
```

然后双击 `.vcd` 文件，用 GTKWave 查看。

## 常见问题

如果运行任务时提示 PowerShell 被禁止执行，请使用“方法二”里的完整命令，因为命令中已经带有 `-ExecutionPolicy Bypass`。

如果 VS Code 里没有出现任务，说明当前打开的不是桌面文件夹，请重新打开：

```text
[已隐去]\Desktop\Lab1-Verilog
```
