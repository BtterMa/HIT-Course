module regfile (
    input         clk,
    input  [4:0]  raddr1,
    output [31:0] rdata1,
    input  [4:0]  raddr2,
    output [31:0] rdata2,
    input         we,
    input  [4:0]  waddr,
    input  [31:0] wdata
);

    // 32个32位寄存器
    reg [31:0] rf [31:0];

    // 同步写
    // 0号寄存器禁止写入
    always @(posedge clk) begin
        if (we && (waddr != 5'b00000)) begin
            rf[waddr] <= wdata;
        end
    end

    // 异步读
    // 0号寄存器始终读出0
    assign rdata1 = (raddr1 == 5'b00000) ? 32'b0 : rf[raddr1];
    assign rdata2 = (raddr2 == 5'b00000) ? 32'b0 : rf[raddr2];

endmodule