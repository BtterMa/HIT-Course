`include "cpu.h"

// 访存段（MEM）
//       1) 接收数据存储器读出的数据（load 指令）；
//       2) 选择最终结果（来自存储器或 ALU）；
//       3) 将结果通过定向总线反馈给 ID 段。
module mem_stage (
    input clk,
    input reset,

    // 流水线控制
    output mem_allow_in,       // MEM 段允许 EXE 段送入数据
    input  exe_to_mem_valid,   // EXE -> MEM 数据有效信号
    input  wb_allow_in,        // 下游 WB 段允许 MEM 段送入数据
    output mem_to_wb_valid,    // MEM -> WB 数据有效信号

    // 数据定向
    output reg mem_valid,
    output [`BYPASS_BUS_WIDTH-1:0] mem_to_id_bypass_bus, // 定向到 ID 段的数据

    // 来自 EXE 段的总线
    input [`EXE_TO_MEM_BUS_WIDTH-1:0] exe_to_mem_bus,

    // 送往 WB 段的总线
    output [`MEM_TO_WB_BUS_WIDTH-1:0] mem_to_wb_bus,

    // CPU 数据存储器接口
    input [31:0] data_sram_rdata  // 数据存储器读出的数据
);

  // 流水段间寄存器
  reg [`EXE_TO_MEM_BUS_WIDTH-1:0] mem_reg;

  wire [31:0] mem_pc;
  wire [31:0] mem_alu_result;
  wire        mem_res_from_mem;
  wire        mem_reg_we;
  wire [ 4:0] mem_reg_waddr;
  assign {mem_pc, mem_alu_result, mem_res_from_mem, mem_reg_we, mem_reg_waddr} = mem_reg;

  // 送往 WB 段的总线
  wire [31:0] final_result;
  assign mem_to_wb_bus = {mem_pc, final_result, mem_reg_we, mem_reg_waddr};

  // 流水线控制
  wire mem_ready_go;

  assign mem_ready_go = 1;
  assign mem_allow_in = !mem_valid || (mem_ready_go && wb_allow_in);
  assign mem_to_wb_valid = mem_valid && mem_ready_go;

  always @(posedge clk) begin
    if (reset) begin
      mem_valid <= 1'b0;
    end else if (mem_allow_in) begin
      mem_valid <= exe_to_mem_valid;
    end
  end

  always @(posedge clk) begin
    if (mem_allow_in && exe_to_mem_valid) begin
      mem_reg <= exe_to_mem_bus;
    end
  end

  // 内部信号
  wire [31:0] mem_result;

  // MEM 段：load 指令取存储器数据，否则取 ALU 结果
  assign mem_result = data_sram_rdata;
  assign final_result = mem_res_from_mem ? mem_result : mem_alu_result;

  // 定向到 ID 段的数据（写使能 + 写地址 + 最终结果）
  assign mem_to_id_bypass_bus = {mem_reg_we, mem_reg_waddr, final_result};

  // ============ 仅用于 debug：流水线时空图 ============
  // 该级没有有效指令时输出高阻(z)，在波形中即显示为"空泡"
  wire [31:0] d_mem_pc = mem_valid ? mem_pc : 32'hz;

endmodule
