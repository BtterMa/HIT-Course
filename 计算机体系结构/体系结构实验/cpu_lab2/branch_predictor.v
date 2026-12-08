
module lab2_btb_predictor (
    input clk, input reset,
    input [31:0] query_pc, output [31:0] predicted_next_pc,
    input update_valid, input [31:0] update_pc,
    input [31:0] update_target, input update_taken,
    input update_unconditional
);
  reg valid [0:63];
  reg [23:0] tag [0:63];
  reg [31:0] target [0:63];
  reg [1:0] counter [0:63];
  reg unconditional [0:63];
  wire [5:0] qi = query_pc[7:2];//查询索引
  wire [5:0] ui = update_pc[7:2];//更新索引
  wire hit = valid[qi] && tag[qi] == query_pc[31:8];
`ifdef DISABLE_BP
  assign predicted_next_pc = query_pc + 32'd4;
`else
  assign predicted_next_pc = hit && (unconditional[qi] || counter[qi][1])
                           ? target[qi] : query_pc + 32'd4;
`endif
  integer i;
  always @(posedge clk) begin
    if (reset) begin
      for (i = 0; i < 64; i = i + 1) begin
        valid[i] <= 1'b0;
        tag[i] <= 0;
        target[i] <= 0;
        counter[i] <= 2'b01;
        unconditional[i] <= 1'b0;
      end
    end else if (update_valid) begin
      valid[ui] <= 1'b1;
      tag[ui] <= update_pc[31:8];
      target[ui] <= update_target;
      unconditional[ui] <= update_unconditional;
      if (!valid[ui] || tag[ui] != update_pc[31:8])//原来没有有效记录或记录的另一条分支
        counter[ui] <= update_taken ? 2'b10 : 2'b01;
      else if (update_taken && counter[ui] != 2'b11)
        counter[ui] <= counter[ui] + 2'b01;
      else if (!update_taken && counter[ui] != 2'b00)
        counter[ui] <= counter[ui] - 2'b01;
    end
  end
endmodule
