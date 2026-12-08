// 根据 13 位操作码 alu_op 对两个 32 位操作数执行运算。
module my_alu (
    input  wire [12:0] alu_op,      
    input  wire [31:0] alu_src1,    
    input  wire [31:0] alu_src2,    
    output wire [31:0] alu_result   
);

  wire op_add;   // 加法
  wire op_sub;   // 减法
  wire op_slt;   // 有符号小于比较
  wire op_sltu;  // 无符号小于比较
  wire op_and;   // 按位与
  wire op_nor;   // 按位或非
  wire op_or;    // 按位或
  wire op_xor;   // 按位异或
  wire op_sll;   // 逻辑左移
  wire op_srl;   // 逻辑右移
  wire op_sra;   // 算术右移
  wire op_lui;   // 加载高位立即数
  wire op_mul;   // 乘法（mul.w）

  // 操作码分解
  assign op_add  = alu_op[0];
  assign op_sub  = alu_op[1];
  assign op_slt  = alu_op[2];
  assign op_sltu = alu_op[3];
  assign op_and  = alu_op[4];
  assign op_nor  = alu_op[5];
  assign op_or   = alu_op[6];
  assign op_xor  = alu_op[7];
  assign op_sll  = alu_op[8];
  assign op_srl  = alu_op[9];
  assign op_sra  = alu_op[10];
  assign op_lui  = alu_op[11];
  assign op_mul  = alu_op[12];

  wire [31:0] add_sub_result;
  wire [31:0] slt_result;
  wire [31:0] sltu_result;
  wire [31:0] and_result;
  wire [31:0] nor_result;
  wire [31:0] or_result;
  wire [31:0] xor_result;
  wire [31:0] lui_result;
  wire [31:0] sll_result;
  wire [63:0] sr64_result;
  wire [31:0] sr_result;
  wire [31:0] mul_result;   // 乘法结果

  // 32 位加法器（通过取反实现减法）
  wire [31:0] adder_a;
  wire [31:0] adder_b;
  wire        adder_cin;
  wire [31:0] adder_result;
  wire        adder_cout;

  assign adder_a = alu_src1;
  assign adder_b = (op_sub | op_slt | op_sltu) ? ~alu_src2 : alu_src2;  // 减法时取反加 1
  assign adder_cin = (op_sub | op_slt | op_sltu) ? 1'b1 : 1'b0;
  assign {adder_cout, adder_result} = adder_a + adder_b + adder_cin;

  // 加减结果
  assign add_sub_result = adder_result;

  // 有符号小于比较：rj < rk 时为 1
  assign slt_result[31:1] = 31'b0;
  assign slt_result[0]    = (alu_src1[31] & ~alu_src2[31])
                        | ((alu_src1[31] ~^ alu_src2[31]) & adder_result[31]);

  // 无符号小于比较：rj < rk 时为 1
  assign sltu_result[31:1] = 31'b0;
  assign sltu_result[0] = ~adder_cout;

  // 按位逻辑运算
  assign and_result = alu_src1 & alu_src2;
  assign or_result  = alu_src1 | alu_src2;
  assign nor_result = ~or_result;
  assign xor_result = alu_src1 ^ alu_src2;
  assign lui_result = alu_src2;

  // 逻辑左移：rj << i5
  assign sll_result = alu_src1 << alu_src2[4:0];

  // 逻辑/算术右移：rj >> i5
  assign sr64_result = {{32{op_sra & alu_src1[31]}}, alu_src1[31:0]} >> alu_src2[4:0];
  assign sr_result = sr64_result[31:0];

  // 乘法：32x32 乘法，取低 32 位（mul.w）
  assign mul_result = alu_src1 * alu_src2;

  // 最终结果选择
  assign alu_result = ({32{op_add|op_sub}} & add_sub_result)
                  | ({32{op_slt       }} & slt_result)
                  | ({32{op_sltu      }} & sltu_result)
                  | ({32{op_and       }} & and_result)
                  | ({32{op_nor       }} & nor_result)
                  | ({32{op_or        }} & or_result)
                  | ({32{op_xor       }} & xor_result)
                  | ({32{op_lui       }} & lui_result)
                  | ({32{op_sll       }} & sll_result)
                  | ({32{op_srl|op_sra}} & sr_result)
                  | ({32{op_mul       }} & mul_result);

endmodule
