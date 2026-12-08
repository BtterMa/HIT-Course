module alu(
    input   [11:0]  alu_op,
    input   [31:0]  alu_src1,
    input   [31:0]  alu_src2,
    output  [31:0]  alu_result
);
    wire op_add;
    wire op_sub;
    wire op_slt;
    wire op_sltu;
    wire op_and;
    wire op_nor;
    wire op_or;
    wire op_xor;
    wire op_sll;
    wire op_srl;
    wire op_sra;
    wire op_movb;

    wire [31:0] add_result;
    wire [31:0] sub_result;
    wire [31:0] slt_result;
    wire [31:0] sltu_result;
    wire [31:0] and_result;
    wire [31:0] nor_result;
    wire [31:0] or_result;
    wire [31:0] xor_result;
    wire [31:0] sll_result;
    wire [31:0] srl_result;
    wire [31:0] sra_result;
    wire [31:0] movb_result;

    wire [31:0] sub_b;
    wire add_cout;
    wire sub_cout;
    wire slt_flag;
    wire sltu_flag;
    wire [4:0] shamt;

    assign op_add    = alu_op[0];
    assign op_sub    = alu_op[1];
    assign op_slt    = alu_op[2];
    assign op_sltu   = alu_op[3];
    assign op_and    = alu_op[4];
    assign op_nor    = alu_op[5];
    assign op_or     = alu_op[6];
    assign op_xor    = alu_op[7];
    assign op_sll    = alu_op[8];
    assign op_srl    = alu_op[9];
    assign op_sra    = alu_op[10];
    assign op_movb   = alu_op[11];

    assign sub_b = ~alu_src2;

    // 例化加法器
    adder u_adder_add(
        .A(alu_src1),
        .B(alu_src2),
        .Cin(1'b0),
        .F(add_result),
        .Cout(add_cout)
    );
    adder u_adder_sub(
        .A(alu_src1),
        .B(sub_b),
        .Cin(1'b1),
        .F(sub_result),
        .Cout(sub_cout)
    );

    // slt 有符号小于
    assign slt_flag  = (alu_src1[31] ^ alu_src2[31]) ? alu_src1[31] : sub_result[31];
    assign slt_result  = {31'b0, slt_flag};

    // sltu 无符号小于
    assign sltu_flag = ~sub_cout;
    assign sltu_result = {31'b0, sltu_flag};

    // 按位逻辑
    assign and_result = alu_src1 & alu_src2;
    assign nor_result = ~(alu_src1 | alu_src2);
    assign or_result  = alu_src1 | alu_src2;
    assign xor_result = alu_src1 ^ alu_src2;

    // 移位
    assign shamt      = alu_src2[4:0];
    assign sll_result = alu_src1 << shamt;
    assign srl_result = alu_src1 >> shamt;
    assign sra_result = $signed(alu_src1) >>> shamt;

    // F = B
    assign movb_result = alu_src2;

    assign alu_result = ({32{op_add  }} & add_result)
                     |  ({32{op_sub  }} & sub_result)
                     |  ({32{op_slt  }} & slt_result)
                     |  ({32{op_sltu }} & sltu_result)
                     |  ({32{op_and  }} & and_result)
                     |  ({32{op_nor  }} & nor_result)
                     |  ({32{op_or   }} & or_result)
                     |  ({32{op_xor  }} & xor_result)
                     |  ({32{op_sll  }} & sll_result)
                     |  ({32{op_srl  }} & srl_result)
                     |  ({32{op_sra  }} & sra_result)
                     |  ({32{op_movb }} & movb_result);

endmodule
