`timescale 1ns / 1ps

// LA32R instruction decoder used by the decoder experiment.
// This module is purely combinational and supports the eight instructions
// required by the official test: add.w, sub.w, xor, slli.w, addi.w,
// ld.w, st.w and b.
module inst_decoder (
    input  [31:0] inst,

    output [ 4:0] rf_raddr1,
    output [ 4:0] rf_raddr2,
    output        rf_we,
    output [ 4:0] rf_waddr,
    output        use_imm,
    output [11:0] alu_op,
    output        mem_en,
    output [ 3:0] mem_we,
    output        res_from_mem,
    output        br_taken,
    output        invalid
);

    // Instruction fields shared by the supported instruction formats.
    wire [4:0] rd = inst[4:0];
    wire [4:0] rj = inst[9:5];
    wire [4:0] rk = inst[14:10];

    // Decode the opcode fields. 3R/2RI5 instructions use 17 opcode bits,
    // 2RI12 instructions use 10 bits, and b uses 6 bits.
    wire inst_add_w  = (inst[31:15] == 17'h00020);
    wire inst_sub_w  = (inst[31:15] == 17'h00022);
    wire inst_xor    = (inst[31:15] == 17'h0002b);
    wire inst_slli_w = (inst[31:15] == 17'h00081);
    wire inst_addi_w = (inst[31:22] == 10'h00a);
    wire inst_ld_w   = (inst[31:22] == 10'h0a2);
    wire inst_st_w   = (inst[31:22] == 10'h0a6);
    wire inst_b      = (inst[31:26] ==  6'h14);

    wire valid = inst_add_w  | inst_sub_w | inst_xor | inst_slli_w |
                 inst_addi_w | inst_ld_w  | inst_st_w | inst_b;

    // Register addresses. st.w reads its store data from rd; all other
    // register-register operations read their second operand from rk.
    assign rf_raddr1 = valid ? rj : 5'b0;
    assign rf_raddr2 = inst_st_w ? rd :
                       (inst_add_w | inst_sub_w | inst_xor) ? rk : 5'b0;
    assign rf_waddr  = (valid && !inst_st_w && !inst_b) ? rd : 5'b0;

    // Register-file and immediate controls.
    assign rf_we   = inst_add_w | inst_sub_w | inst_xor | inst_slli_w |
                     inst_addi_w | inst_ld_w;
    assign use_imm = inst_slli_w | inst_addi_w | inst_ld_w | inst_st_w;

    // ALU one-hot encoding is identical to the ALU experiment:
    // bit 0 add, bit 1 sub, bit 7 xor, bit 8 logical left shift.
    assign alu_op = ({12{inst_add_w | inst_addi_w | inst_ld_w | inst_st_w}} & 12'h001) |
                    ({12{inst_sub_w}}                                  & 12'h002) |
                    ({12{inst_xor}}                                    & 12'h080) |
                    ({12{inst_slli_w}}                                 & 12'h100);

    // Memory and branch controls.
    assign mem_en       = inst_ld_w | inst_st_w;
    assign mem_we       = {4{inst_st_w}};
    assign res_from_mem = inst_ld_w;
    assign br_taken     = inst_b;

    // For an unsupported instruction, all enable signals above naturally
    // become zero and invalid is asserted. Outputs therefore never contain X/Z.
    assign invalid = !valid;

endmodule
