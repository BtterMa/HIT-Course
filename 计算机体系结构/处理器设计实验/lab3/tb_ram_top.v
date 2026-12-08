`timescale 1ns / 1ps

module tb_ram_top;

reg clk;
reg [15:0] ram_addr;
reg [31:0] ram_wdata;
reg ram_wen;

wire [31:0] ram_rdata;

ram_top uut (
    .clk(clk),
    .ram_addr(ram_addr),
    .ram_wdata(ram_wdata),
    .ram_wen(ram_wen),
    .ram_rdata(ram_rdata)
);

initial begin
    clk = 0;
    forever #5 clk = ~clk;
end

initial begin
    ram_addr  = 0;
    ram_wdata = 0;
    ram_wen   = 0;

    #20;

    // 写 RAM[4]
    ram_addr  = 16'h0004;
    ram_wdata = 32'h12345678;
    ram_wen   = 1;

    #10;

    // 停止写
    ram_wen = 0;

    // 继续访问地址4
    ram_addr = 16'h0004;

    #20;

    $finish;
end

endmodule