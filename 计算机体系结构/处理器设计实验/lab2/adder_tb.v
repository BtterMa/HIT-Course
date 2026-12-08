`timescale 1ns/1ps
module tb_adder;
reg  [31:0] A;
reg  [31:0] B;
reg         Cin;
wire [31:0] F;
wire        Cout;

adder u_adder(
    .A(A),
    .B(B),
    .Cin(Cin),
    .F(F),
    .Cout(Cout)
);

initial begin
    // Testcase1: 普通加法 1+2，Cin=0
    A = 32'd1;   B = 32'd2;    Cin = 1'b0; #10;
    // Testcase2: 0xFFFFFFFF + 1，Cin=0，溢出产生进位
    A = 32'hFFFFFFFF; B = 32'd1; Cin = 1'b0; #10;
    // Testcase3: Cin=1，5+7+1=13
    A = 32'd5;   B = 32'd7;    Cin = 1'b1; #10;
    // Testcase4: 全0输入
    A = 32'd0;   B = 32'd0;    Cin = 1'b0; #10;
    // Testcase5: 模拟减法 5-2 = 5 + ~2 +1
    A = 32'd5;   B = ~32'd2;   Cin = 1'b1; #10;
    // Testcase6: 有符号正数最大值 +1
    A = 32'h7FFFFFFF; B=32'd1; Cin=1'b0; #10;

    #10;
    $finish;
end

initial begin
    $dumpfile("wave_adder.vcd");
    $dumpvars(0, tb_adder);
end
endmodule
