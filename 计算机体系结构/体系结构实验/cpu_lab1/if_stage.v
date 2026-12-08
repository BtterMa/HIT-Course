`include "cpu.h"

// 取指段（IF）
// 每个周期根据当前 PC 从指令存储器取出一条指令，送给译码段。
// 同时接收译码段的分支跳转信息，在发生跳转时更新 PC。
module if_stage (
    input clk,
    input reset,

    // 流水线控制
    input  id_allow_in,        // 下游 ID 段允许 IF 段送入数据
    output if_to_id_valid,     // IF -> ID 数据有效信号

    // 送往 ID 段的总线（pc + inst）
    output [`IF_TO_ID_BUS_WIDTH-1:0] if_to_id_bus,

    // 来自 ID 段的总线（分支跳转信息）
    input [`ID_TO_IF_BUS_WIDTH-1:0] id_to_if_bus,

    // CPU 指令存储器接口
    output        inst_sram_en,     // 指令存储器读使能
    output [31:0] inst_sram_addr,   // 指令存储器读地址
    input  [31:0] inst_sram_rdata   // 指令存储器读出的数据
);

  // 来自 ID 段的分支跳转信息
  wire        br_taken;        // 分支是否发生
  wire [31:0] br_target;       // 分支目标地址
  wire        br_taken_cancel; // 分支取消信号（分支发生时清空流水线）
  assign {br_taken, br_target, br_taken_cancel} = id_to_if_bus;

  // 送往 ID 段的总线
  reg  [31:0] if_pc;           // 当前指令的 PC
  wire [31:0] inst;            // 当前取出的指令
  assign if_to_id_bus = {if_pc, inst};

  // 内部信号
  wire [31:0] seq_pc;          // 顺序执行的下一条 PC（pc + 4）
  wire [31:0] nextpc;          // 实际的下一条 PC（分支则取目标，否则顺序）

  // 流水线控制
  reg  if_valid;
  wire pre_if_valid;           // 预取指段有效
  wire if_allow_in;
  wire if_ready_go;

  always @(posedge clk) begin
    if (reset) begin
      if_valid <= 1'b0;
    end else if (if_allow_in) begin
      if_valid <= pre_if_valid;
    end else if (br_taken_cancel) begin
      if_valid <= 1'b0;
    end
  end

  // 预取指段
  assign seq_pc = if_pc + 3'h4;
  assign nextpc = br_taken ? br_target : seq_pc;
  assign pre_if_valid = ~reset;

  // 取指段
  assign if_ready_go = 1;
  assign if_to_id_valid = if_valid && if_ready_go;
  assign if_allow_in = !if_valid || (if_ready_go && id_allow_in);

  always @(posedge clk) begin
    if (reset) begin
      // 复位时令 nextpc 指向 0x00000000，即实验一测试用例的起始地址
      if_pc <= 32'hfffffffc;
    end else if (if_allow_in && pre_if_valid) begin
      if_pc <= nextpc;
    end
  end

  // 指令存储器为同步读：本拍给出地址，下一拍得到数据
  assign inst_sram_en   = pre_if_valid && if_allow_in;  // 复位期间不访问存储器
  assign inst_sram_addr = nextpc;
  assign inst           = inst_sram_rdata;

  // 该级没有有效指令时输出高阻(z)，在波形中即显示为"空泡"，让图好看
  wire [31:0] d_pre_if_pc = (pre_if_valid && if_allow_in) ? nextpc : 32'hz;
  wire [31:0] d_if_pc     = if_valid ? if_pc : 32'hz;

endmodule
