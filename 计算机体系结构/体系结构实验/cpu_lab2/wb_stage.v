`include "cpu.h"
`default_nettype wire

// 写回段（WB）
//       1) 将最终结果写回寄存器堆（写回信息经 wb_to_id_bus 送给 ID 段的寄存器堆）；
//       2) 输出供自动测试环境比对的 debug 信号。
module wb_stage (
    input clk,
    input reset,

    // 流水线控制
    output wb_allow_in,        // WB 段允许 MEM 段送入数据
    input  mem_to_wb_valid,    // MEM -> WB 数据有效信号
    output reg wb_valid,

    // 来自 MEM 段的总线
    input [`MEM_TO_WB_BUS_WIDTH-1:0] mem_to_wb_bus,

    // 送往 ID 段的总线（寄存器堆写回）
    output [`WB_TO_ID_BUS_WIDTH-1:0] wb_to_id_bus,

    // debug 接口
    output [31:0] debug_wb_pc,      // 当前写回指令的 PC
    output        debug_wb_rf_wen,  // 当前寄存器组写使能（单周期高有效）
    output [ 4:0] debug_wb_rf_wnum, // 当前写回的寄存器编号
    output [31:0] debug_wb_rf_wdata // 当前写回的数据
);

  // 流水段间寄存器
  reg [`MEM_TO_WB_BUS_WIDTH-1:0] wb_reg;
  wire [31:0] wb_pc;
  wire [31:0] wb_final_result;
  wire        wb_reg_we;
  wire [ 4:0] wb_reg_waddr;
  assign {wb_pc, wb_final_result, wb_reg_we, wb_reg_waddr} = wb_reg;

  // 送往 ID 段的总线
  assign wb_to_id_bus = {wb_valid && wb_reg_we && !reset, wb_reg_waddr, wb_final_result};

  // 流水线控制
  wire wb_ready_go;
  wire wb_to_id_valid;

  assign wb_ready_go = 1;
  assign wb_allow_in = !wb_valid || wb_ready_go;
  assign wb_to_id_valid = wb_valid && wb_ready_go;

  always @(posedge clk) begin
    if (reset) begin
      wb_valid <= 1'b0;
    end else if (wb_allow_in) begin
      wb_valid <= mem_to_wb_valid;
    end
  end

  always @(posedge clk) begin
    if (wb_allow_in && mem_to_wb_valid) begin
      wb_reg <= mem_to_wb_bus;
    end
  end

  // debug 接口：仅在 WB 段有效且确实写回寄存器时拉高写使能，
  // 保证 debug_wb_rf_wen 恰好保持一个周期的高电平。
  assign debug_wb_pc      = wb_pc;
  assign debug_wb_rf_wen  = wb_to_id_valid ? wb_reg_we : 1'b0;
  assign debug_wb_rf_wnum = wb_reg_waddr;
  assign debug_wb_rf_wdata = wb_final_result;

  // ============ 仅用于 debug ============
  // 该级没有有效指令时输出高阻(z)，在波形中即显示为"空泡"
  wire [31:0] d_wb_pc = wb_valid ? wb_pc : 32'hz;

endmodule
