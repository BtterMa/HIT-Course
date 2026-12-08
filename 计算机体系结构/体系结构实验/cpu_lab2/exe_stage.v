`include "cpu.h"

// 执行段（EXE）
//       1) 完成 ALU 运算；
//       2) 对访存指令发出数据存储器读/写请求；
//       3) 将运算结果通过定向总线反馈给 ID 段。
module exe_stage (
    input clk,
    input reset,

    // 流水线控制
    output exe_allow_in,       // EXE 段允许 ID 段送入数据
    input  id_to_exe_valid,    // ID -> EXE 数据有效信号
    input  mem_allow_in,       // 下游 MEM 段允许 EXE 段送入数据
    output exe_to_mem_valid,   // EXE -> MEM 数据有效信号

    // 冒险检测 && 数据定向
    output reg exe_valid,
    output [`BYPASS_BUS_WIDTH-1:0] exe_to_id_bypass_bus, // 定向到 ID 段的数据
    output exe_is_load,                                  // 当前是否为 load 指令

    // 来自 ID 段的总线
    input [`ID_TO_EXE_BUS_WIDTH-1:0] id_to_exe_bus,

    // 送往 MEM 段的总线
    output [`EXE_TO_MEM_BUS_WIDTH-1:0] exe_to_mem_bus,

    // CPU 数据存储器接口
    output        data_sram_en,    // 数据存储器读/写使能
    output [ 3:0] data_sram_wen,   // 数据存储器写使能
    output [31:0] data_sram_addr,  // 数据存储器读/写地址
    output [31:0] data_sram_wdata  // 写入数据存储器的数据
);

  // 流水段间寄存器
  reg [`ID_TO_EXE_BUS_WIDTH-1:0] exe_reg;

  wire [31:0] exe_pc;
  wire [31:0] exe_rj_value;
  wire [31:0] exe_rkd_value;
  wire [31:0] exe_imm;
  wire [12:0] exe_alu_op;
  wire        exe_src1_is_pc;
  wire        exe_src2_is_imm;
  wire        exe_res_from_mem;
  wire        exe_reg_we;
  wire        exe_mem_en;
  wire [ 3:0] exe_mem_we;
  wire [ 4:0] exe_reg_waddr;
  assign {
    exe_pc,
    exe_rj_value,
    exe_rkd_value,
    exe_imm,
    exe_alu_op,
    exe_src1_is_pc,
    exe_src2_is_imm,
    exe_res_from_mem,
    exe_reg_we,
    exe_mem_en,
    exe_mem_we,
    exe_reg_waddr
  } = exe_reg;

  // 送往 MEM 段的总线
  wire [31:0] alu_result;
  assign exe_to_mem_bus = {exe_pc, alu_result, exe_res_from_mem, exe_reg_we, exe_reg_waddr};

  // 流水线控制
  wire exe_ready_go;

  assign exe_ready_go = 1;
  assign exe_allow_in = !exe_valid || (exe_ready_go && mem_allow_in);
  assign exe_to_mem_valid = exe_valid && exe_ready_go;

  always @(posedge clk) begin
    if (reset) begin
      exe_valid <= 1'b0;
    end else if (exe_allow_in) begin
      exe_valid <= id_to_exe_valid;
    end
  end

  always @(posedge clk) begin
    if (exe_allow_in && id_to_exe_valid) begin
      exe_reg <= id_to_exe_bus;
    end
  end

  // 内部信号
  wire [12:0] alu_op;
  wire [31:0] alu_src1;
  wire [31:0] alu_src2;

  // EXE 段：选择 ALU 操作数
  assign alu_op   = exe_alu_op;
  assign alu_src1 = exe_src1_is_pc ? exe_pc : exe_rj_value;
  assign alu_src2 = exe_src2_is_imm ? exe_imm : exe_rkd_value;

  my_alu u_alu (
      .alu_op    (alu_op),
      .alu_src1  (alu_src1),
      .alu_src2  (alu_src2),
      .alu_result(alu_result)
  );

  // 数据存储器接口：仅访存指令且 EXE 段有效时使能
  assign data_sram_en    = exe_mem_en && exe_valid && !reset;
  assign data_sram_wen   = {4{exe_valid && !reset}} & exe_mem_we;
  assign data_sram_addr  = data_sram_en ? alu_result : 32'b0;
  assign data_sram_wdata = exe_rkd_value;

  // 定向到 ID 段的数据（写使能 + 写地址 + 运算结果）
  assign exe_to_id_bypass_bus = {exe_reg_we, exe_reg_waddr, alu_result};
  // load 指令标志（mem_en 且非写）
  assign exe_is_load = exe_mem_en && !exe_mem_we[0];

  // ============ 仅用于 debug ============
  // 该级没有有效指令时输出高阻(z)，在波形中即显示为"空泡"
  wire [31:0] d_exe_pc = exe_valid ? exe_pc : 32'hz;

endmodule
