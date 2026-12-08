`include "cpu.h"

module if_stage (
    input clk, input reset, input id_allow_in,
    output if_to_id_valid,
    output [`IF_TO_ID_BUS_WIDTH-1:0] if_to_id_bus,
    input [`ID_TO_IF_BUS_WIDTH-1:0] id_to_if_bus,
    output inst_sram_en, output [31:0] inst_sram_addr,
    input [31:0] inst_sram_rdata
);
  reg [31:0] if_pc;
  reg if_valid;
  wire redirect_valid, update_valid, update_taken, update_unconditional;
  wire [31:0] redirect_target, update_pc, update_target;
  assign {redirect_valid, redirect_target, update_valid, update_pc,
          update_target, update_taken, update_unconditional} = id_to_if_bus;
  wire [31:0] predicted_next_pc;

//预测器在IF内部例化，预测如何影响IF
  lab2_btb_predictor predictor (
      .clk(clk), .reset(reset), .query_pc(if_pc),
      .predicted_next_pc(predicted_next_pc),
      .update_valid(update_valid), .update_pc(update_pc),
      .update_target(update_target), .update_taken(update_taken),
      .update_unconditional(update_unconditional)
  );

  wire if_allow_in = !if_valid || id_allow_in;
  wire [31:0] nextpc = redirect_valid ? redirect_target : predicted_next_pc;//最终选择的下一条地址
  assign inst_sram_en = !reset && (redirect_valid || if_allow_in);
  assign inst_sram_addr = nextpc;
  assign if_to_id_valid = if_valid;
  
  assign if_to_id_bus = {if_pc, inst_sram_rdata, predicted_next_pc};
  always @(posedge clk) begin
    if (reset) begin
      if_valid <= 1'b0;
      if_pc <= 32'hfffffffc;
    end else if (inst_sram_en) begin
      if_valid <= 1'b1;
      if_pc <= nextpc;
    end
  end
  wire [31:0] d_if_pc = if_valid ? if_pc : 32'hz;
endmodule
