module adder(
    input      [31:0] A,
    input      [31:0] B,
    input             Cin,
    output reg [31:0] F,
    output reg        Cout
);
// 组合逻辑加法器
always @(*) begin
    {Cout, F} = A + B + Cin;
end
endmodule
