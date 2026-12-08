`timescale 1ns/1ps
module tb_alu;
reg  [11:0] alu_op;
reg  [31:0] alu_src1;
reg  [31:0] alu_src2;
wire [31:0] alu_result;

alu u_alu(
    .alu_op(alu_op),
    .alu_src1(alu_src1),
    .alu_src2(alu_src2),
    .alu_result(alu_result)
);

initial begin
    // 1. add A=1, B=2
    alu_op = 12'b000000000001; alu_src1=32'd1; alu_src2=32'd2; #10;
    // 2. sub A=5, B=2 5-2=3
    alu_op = 12'b000000000010; alu_src1=32'd5; alu_src2=32'd2; #10;
    // 3. slt A=-1, B=2，有符号 -1<2 → 1
    alu_op = 12'b000000000100; alu_src1=32'hFFFFFFFF; alu_src2=32'd2; #10;
    // 4. sltu A=1, B=2 无符号 1<2 →1
    alu_op = 12'b000000001000; alu_src1=32'd1; alu_src2=32'd2; #10;
    //5. and
    alu_op = 12'b000000010000; alu_src1=32'h0000000F; alu_src2=32'h00000033; #10;
    //6. nor ~(0x0F | 0x33)
    alu_op = 12'b000000100000; alu_src1=32'h0000000F; alu_src2=32'h00000033; #10;
    //7. or
    alu_op = 12'b000001000000; alu_src1=32'h0000000F; alu_src2=32'h00000033; #10;
    //8. xor
    alu_op = 12'b000100000000; alu_src1=32'h0000000F; alu_src2=32'h00000033; #10;
    //9. sll A=0x00000001 <<3 → 8
    alu_op = 12'b001000000000; alu_src1=32'h00000001; alu_src2=32'd3; #10;
    //10. srl A=0x00000008 >>3 →1
    alu_op = 12'b010000000000; alu_src1=32'h00000008; alu_src2=32'd3; #10;
    //11. sra A=0xFFFFFFFF(-1) >>>2 还是0xFFFFFFFF
    alu_op = 12'b100000000000; alu_src1=32'hFFFFFFFF; alu_src2=32'd2; #10;
    //12. F=B
    alu_op = 12'b000000000000; alu_src1=32'd100; alu_src2=32'd200; #10;
    alu_op = 12'b100000000000; alu_src1=32'd100; alu_src2=32'd200; #10;
    alu_op = 12'b000000000000; #10;
    $finish;
end
initial begin
    $dumpfile("wave.vcd");
    $dumpvars(0,tb_alu);
end
endmodule
