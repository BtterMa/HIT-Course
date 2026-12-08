// 寄存器堆
// 32 个 32 位通用寄存器，r0 恒为 0，双读口 + 单写口。
module regfile(
    input  wire        clk,
    // 读端口 1
    input  wire [ 4:0] raddr1,
    output wire [31:0] rdata1,
    // 读端口 2
    input  wire [ 4:0] raddr2,
    output wire [31:0] rdata2,
    // 写端口
    input  wire        we,       // 写使能，高有效
    input  wire [ 4:0] waddr,    // 写地址
    input  wire [31:0] wdata     // 写数据
);

  reg [31:0] rf[31:0];

  // 写操作（上升沿）
  always @(posedge clk) begin
    if (we) rf[waddr] <= wdata;
  end

  // 读端口 1：r0 恒读 0
  assign rdata1 = (raddr1==5'b0) ? 32'b0 : rf[raddr1];

  // 读端口 2：r0 恒读 0
  assign rdata2 = (raddr2==5'b0) ? 32'b0 : rf[raddr2];

endmodule
