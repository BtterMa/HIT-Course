`timescale 1ns / 1ps

module tb_regfile;

    reg         clk;
    reg  [4:0]  raddr1;
    reg  [4:0]  raddr2;
    reg         we;
    reg  [4:0]  waddr;
    reg  [31:0] wdata;

    wire [31:0] rdata1;
    wire [31:0] rdata2;

    regfile uut (
        .clk    (clk),
        .raddr1 (raddr1),
        .rdata1 (rdata1),
        .raddr2 (raddr2),
        .rdata2 (rdata2),
        .we     (we),
        .waddr  (waddr),
        .wdata  (wdata)
    );

    // 10ns一个周期
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // 写寄存器任务
    task write_reg;
        input [4:0] addr;
        input [31:0] data;
        begin
            @(negedge clk);

            we    = 1'b1;
            waddr = addr;
            wdata = data;

            @(posedge clk);
            #1;

            @(negedge clk);
            we = 1'b0;
        end
    endtask

    initial begin

        raddr1 = 0;
        raddr2 = 0;

        we    = 0;
        waddr = 0;
        wdata = 0;

        // 等待两个周期
        repeat(2) @(posedge clk);

        // =========================
        // 测试1：写r1
        // =========================

        write_reg(
            5'd1,
            32'h1234_5678
        );

        // =========================
        // 测试2：写r2
        // =========================

        write_reg(
            5'd2,
            32'hAABB_CCDD
        );

        // =========================
        // 测试3：同时读r1和r2
        // =========================

        @(negedge clk);

        raddr1 = 5'd1;
        raddr2 = 5'd2;

        #1;

        $display(
            "r1 = %h, r2 = %h",
            rdata1,
            rdata2
        );

        // 应该得到
        // r1 = 12345678
        // r2 = AABBCCDD


        // =========================
        // 测试4：向r0写入FFFFFFFF
        // =========================

        write_reg(
            5'd0,
            32'hFFFF_FFFF
        );

        @(negedge clk);

        raddr1 = 5'd0;

        #1;

        $display(
            "r0 = %h",
            rdata1
        );

        // 应该仍然为0


        // =========================
        // 测试5：
        // 同一个寄存器同时读写
        // =========================

        write_reg(
            5'd3,
            32'h1111_1111
        );

        @(negedge clk);

        raddr1 = 5'd3;

        we    = 1'b1;
        waddr = 5'd3;
        wdata = 32'h2222_2222;

        #1;

        // 时钟沿之前应该是旧值
        $display(
            "Before clock: r3 = %h",
            rdata1
        );

        @(posedge clk);

        #1;

        // 时钟沿之后应该变成新值
        $display(
            "After clock: r3 = %h",
            rdata1
        );

        @(negedge clk);

        we = 0;

        #20;

        $finish;

    end

endmodule