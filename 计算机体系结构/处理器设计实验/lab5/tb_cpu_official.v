`timescale 1ns / 1ps

// =============================================================================
// LAB4 单周期 CPU 独立自检测试平台
// =============================================================================
// 测试内容严格采用实验说明中的 0x00~0x88 指令序列。
//
// 使用方法：
//   1. 将本文件作为 Simulation Source 加入 Vivado 工程；
//   2. 保证被测 cpu.v 作为 Design Source 存在；
//   3. 将 tb_cpu_official 设置为 Simulation Top；
//   4. Run Behavioral Simulation，然后执行 run all；
//   5. 22 次有效写回全部正确时，控制台打印 Accepted。
//
// 说明：
//   - 指令存储器采用组合读；
//   - 数据存储器采用组合读、时钟上升沿按字节写；
//   - 测试平台只在 debug_wb_rf_wen=1 时检查写回，与官方检查方式一致；
//   - 写 r0 的指令不应产生有效写回，因此不列入期望答案。
// =============================================================================

module tb_cpu_official;

    reg clk;
    reg resetn;

    // -------------------------- CPU 指令存储器接口 ------------------------
    wire        inst_sram_en;
    wire [31:0] inst_sram_addr;
    wire [31:0] inst_sram_rdata;

    // -------------------------- CPU 数据存储器接口 ------------------------
    wire        data_sram_en;
    wire [3:0]  data_sram_wen;
    wire [31:0] data_sram_addr;
    wire [31:0] data_sram_wdata;
    wire [31:0] data_sram_rdata;

    // ----------------------------- 调试接口 -------------------------------
    wire [31:0] debug_wb_pc;
    wire        debug_wb_rf_wen;
    wire [4:0]  debug_wb_rf_wnum;
    wire [31:0] debug_wb_rf_wdata;

    // 被测 CPU。端口名称与实验要求一致。
    cpu dut(
        .clk               (clk),
        .resetn            (resetn),
        .inst_sram_en      (inst_sram_en),
        .inst_sram_addr    (inst_sram_addr),
        .inst_sram_rdata   (inst_sram_rdata),
        .data_sram_en      (data_sram_en),
        .data_sram_wen     (data_sram_wen),
        .data_sram_addr    (data_sram_addr),
        .data_sram_wdata   (data_sram_wdata),
        .data_sram_rdata   (data_sram_rdata),
        .debug_wb_pc       (debug_wb_pc),
        .debug_wb_rf_wen   (debug_wb_rf_wen),
        .debug_wb_rf_wnum  (debug_wb_rf_wnum),
        .debug_wb_rf_wdata (debug_wb_rf_wdata)
    );

    // 64 个 32 位指令存储单元，足以覆盖本次测试的地址范围。
    reg [31:0] inst_mem [0:63];

    // 256 个 32 位数据存储单元。本测试实际只使用地址 0x0 和 0x4。
    reg [31:0] data_mem [0:255];

    // 指令和数据存储器采用字节地址，因此地址右移两位后作为数组下标。
    // inst_sram_en=0 时给出 0；本 CPU 正常情况下始终令其为 1。
    assign inst_sram_rdata = inst_sram_en
                           ? inst_mem[inst_sram_addr[7:2]]
                           : 32'b0;

    // ld.w 使用组合读，因此地址产生后可在同一周期得到读取结果。
    assign data_sram_rdata = data_sram_en
                           ? data_mem[data_sram_addr[9:2]]
                           : 32'b0;

    // st.w 在时钟上升沿写入。四位 wen 分别控制四个字节。
    always @(posedge clk) begin
        if (resetn && data_sram_en) begin
            if (data_sram_wen[0])
                data_mem[data_sram_addr[9:2]][7:0]   <= data_sram_wdata[7:0];
            if (data_sram_wen[1])
                data_mem[data_sram_addr[9:2]][15:8]  <= data_sram_wdata[15:8];
            if (data_sram_wen[2])
                data_mem[data_sram_addr[9:2]][23:16] <= data_sram_wdata[23:16];
            if (data_sram_wen[3])
                data_mem[data_sram_addr[9:2]][31:24] <= data_sram_wdata[31:24];
        end
    end

    // 22 次有效寄存器写回的标准答案。
    reg [31:0] expected_pc   [0:21];
    reg [4:0]  expected_wnum [0:21];
    reg [31:0] expected_data [0:21];

    integer i;
    integer write_count;
    integer cycle_count;
    integer error_count;

    // 10 ns 时钟周期。
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    initial begin
        resetn     = 1'b0;
        write_count = 0;
        cycle_count = 0;
        error_count = 0;

        // 默认用 b 0 填充指令存储器，避免未初始化单元产生 X。
        for (i = 0; i < 64; i = i + 1)
            inst_mem[i] = 32'h5000_0000;

        // 数据存储器清零。
        for (i = 0; i < 256; i = i + 1)
            data_mem[i] = 32'b0;

        // -----------------------------------------------------------------
        // 官方指令序列：数组下标等于 PC/4
        // -----------------------------------------------------------------
        inst_mem[ 0] = 32'h0280_1400; // 0x00: addi.w r0,  r0,  5（写 r0 无效）
        inst_mem[ 1] = 32'h029f_a401; // 0x04: addi.w r1,  r0,  2025
        inst_mem[ 2] = 32'h02a2_0022; // 0x08: addi.w r2,  r1, -1920
        inst_mem[ 3] = 32'h0384_5003; // 0x0c: ori    r3,  r0,  0x114
        inst_mem[ 4] = 32'h0040_b064; // 0x10: slli.w r4,  r3,  12
        inst_mem[ 5] = 32'h0394_5085; // 0x14: ori    r5,  r4,  0x514
        inst_mem[ 6] = 32'h02be_5c06; // 0x18: addi.w r6,  r0, -105
        inst_mem[ 7] = 32'h0010_1847; // 0x1c: add.w  r7,  r2,  r6
        inst_mem[ 8] = 32'h0011_1868; // 0x20: sub.w  r8,  r3,  r6
        inst_mem[ 9] = 32'h0011_1c88; // 0x24: sub.w  r8,  r4,  r7
        inst_mem[10] = 32'h0011_1428; // 0x28: sub.w  r8,  r1,  r5
        inst_mem[11] = 32'h0015_a0e0; // 0x2c: xor    r0,  r7,  r8（写 r0 无效）
        inst_mem[12] = 32'h0015_a0a9; // 0x30: xor    r9,  r5,  r8
        inst_mem[13] = 32'h001c_092a; // 0x34: mul.w  r10, r9,  r2
        inst_mem[14] = 32'h0220_014b; // 0x38: slti   r11, r10, -2048
        inst_mem[15] = 32'h0213_480c; // 0x3c: slti   r12, r0,  1234
        inst_mem[16] = 32'h2980_0005; // 0x40: st.w   r5,  r0,  0
        inst_mem[17] = 32'h2980_1001; // 0x44: st.w   r1,  r0,  4
        inst_mem[18] = 32'h28be_5c4d; // 0x48: ld.w   r13, r2, -105 -> M[0]
        inst_mem[19] = 32'h28bb_c06e; // 0x4c: ld.w   r14, r3, -272 -> M[4]
        inst_mem[20] = 32'h5c00_08ad; // 0x50: bne    r5,  r13, +8（不跳）
        inst_mem[21] = 32'h0380_0001; // 0x54: ori    r1,  r0,  0
        inst_mem[22] = 32'h5c00_0800; // 0x58: bne    r0,  r0,  +8（不跳）
        inst_mem[23] = 32'h0015_8021; // 0x5c: xor    r1,  r1,  r0
        inst_mem[24] = 32'h5c00_09a0; // 0x60: bne    r13, r0,  +8 -> 0x68
        inst_mem[25] = 32'h0010_0001; // 0x64: add.w  r1,  r0,  r0（应被跳过）
        inst_mem[26] = 32'h5000_0c00; // 0x68: b      +12 -> 0x74
        inst_mem[27] = 32'h02b0_0443; // 0x6c: addi.w r3,  r2, -1023
        inst_mem[28] = 32'h5000_0c00; // 0x70: b      +12 -> 0x7c
        inst_mem[29] = 32'h0390_1022; // 0x74: ori    r2,  r1,  0x404
        inst_mem[30] = 32'h53ff_f7ff; // 0x78: b      -12 -> 0x6c
        inst_mem[31] = 32'h001c_0c64; // 0x7c: mul.w  r4,  r3,  r3
        inst_mem[32] = 32'h001c_0cc5; // 0x80: mul.w  r5,  r6,  r3
        inst_mem[33] = 32'h5000_0000; // 0x84: b       0（死循环，测试结束）
        inst_mem[34] = 32'h0010_0000; // 0x88: add.w  r0,  r0,  r0（不可执行到）

        // -----------------------------------------------------------------
        // 官方执行路径上应出现的 22 次有效寄存器写回
        // -----------------------------------------------------------------
        expected_pc[ 0] = 32'h0000_0004; expected_wnum[ 0] = 5'd1;  expected_data[ 0] = 32'h0000_07e9;
        expected_pc[ 1] = 32'h0000_0008; expected_wnum[ 1] = 5'd2;  expected_data[ 1] = 32'h0000_0069;
        expected_pc[ 2] = 32'h0000_000c; expected_wnum[ 2] = 5'd3;  expected_data[ 2] = 32'h0000_0114;
        expected_pc[ 3] = 32'h0000_0010; expected_wnum[ 3] = 5'd4;  expected_data[ 3] = 32'h0011_4000;
        expected_pc[ 4] = 32'h0000_0014; expected_wnum[ 4] = 5'd5;  expected_data[ 4] = 32'h0011_4514;
        expected_pc[ 5] = 32'h0000_0018; expected_wnum[ 5] = 5'd6;  expected_data[ 5] = 32'hffff_ff97;
        expected_pc[ 6] = 32'h0000_001c; expected_wnum[ 6] = 5'd7;  expected_data[ 6] = 32'h0000_0000;
        expected_pc[ 7] = 32'h0000_0020; expected_wnum[ 7] = 5'd8;  expected_data[ 7] = 32'h0000_017d;
        expected_pc[ 8] = 32'h0000_0024; expected_wnum[ 8] = 5'd8;  expected_data[ 8] = 32'h0011_4000;
        expected_pc[ 9] = 32'h0000_0028; expected_wnum[ 9] = 5'd8;  expected_data[ 9] = 32'hffee_c2d5;
        expected_pc[10] = 32'h0000_0030; expected_wnum[10] = 5'd9;  expected_data[10] = 32'hffff_87c1;
        expected_pc[11] = 32'h0000_0034; expected_wnum[11] = 5'd10; expected_data[11] = 32'hffce_ae29;
        expected_pc[12] = 32'h0000_0038; expected_wnum[12] = 5'd11; expected_data[12] = 32'h0000_0001;
        expected_pc[13] = 32'h0000_003c; expected_wnum[13] = 5'd12; expected_data[13] = 32'h0000_0001;
        expected_pc[14] = 32'h0000_0048; expected_wnum[14] = 5'd13; expected_data[14] = 32'h0011_4514;
        expected_pc[15] = 32'h0000_004c; expected_wnum[15] = 5'd14; expected_data[15] = 32'h0000_07e9;
        expected_pc[16] = 32'h0000_0054; expected_wnum[16] = 5'd1;  expected_data[16] = 32'h0000_0000;
        expected_pc[17] = 32'h0000_005c; expected_wnum[17] = 5'd1;  expected_data[17] = 32'h0000_0000;
        expected_pc[18] = 32'h0000_0074; expected_wnum[18] = 5'd2;  expected_data[18] = 32'h0000_0404;
        expected_pc[19] = 32'h0000_006c; expected_wnum[19] = 5'd3;  expected_data[19] = 32'h0000_0005;
        expected_pc[20] = 32'h0000_007c; expected_wnum[20] = 5'd4;  expected_data[20] = 32'h0000_0019;
        expected_pc[21] = 32'h0000_0080; expected_wnum[21] = 5'd5;  expected_data[21] = 32'hffff_fdf3;

        // 保持若干时钟周期复位，使 PC 稳定在 0。
        repeat (5) @(posedge clk);
        resetn <= 1'b1;
    end

    // ---------------------------------------------------------------------
    // 自动检查器
    // ---------------------------------------------------------------------
    always @(posedge clk) begin
        if (!resetn) begin
            write_count <= 0;
            cycle_count <= 0;
            error_count <= 0;
        end
        else begin
            cycle_count <= cycle_count + 1;

            // debug_wb_rf_wen 本身不能出现 X/Z。
            if ((debug_wb_rf_wen !== 1'b0) &&
                (debug_wb_rf_wen !== 1'b1)) begin
                $display("ERROR: debug_wb_rf_wen is unknown at time %0t", $time);
                $finish;
            end

            if (debug_wb_rf_wen === 1'b1) begin
                // 写使能有效时，其他调试信号也不能包含 X/Z。
                if ((^debug_wb_pc       === 1'bx) ||
                    (^debug_wb_rf_wnum  === 1'bx) ||
                    (^debug_wb_rf_wdata === 1'bx)) begin
                    $display("ERROR: unknown debug signal at time %0t", $time);
                    $display("  pc=%h, wnum=%h, wdata=%h",
                             debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata);
                    $finish;
                end

                // 22 次答案之后不应再出现有效寄存器写回。
                if (write_count >= 22) begin
                    $display("ERROR: unexpected extra register write");
                    $display("  actual: pc=%h, r%0d=%h",
                             debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata);
                    $finish;
                end

                if ((debug_wb_pc       !== expected_pc[write_count])   ||
                    (debug_wb_rf_wnum  !== expected_wnum[write_count]) ||
                    (debug_wb_rf_wdata !== expected_data[write_count])) begin
                    error_count = error_count + 1;
                    $display("Wrong Answer at write #%0d", write_count + 1);
                    $display("  expected: pc=%h, r%0d=%h",
                             expected_pc[write_count],
                             expected_wnum[write_count],
                             expected_data[write_count]);
                    $display("  actual  : pc=%h, r%0d=%h",
                             debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata);
                    $finish;
                end
                else begin
                    $display("PASS #%0d: pc=%h, r%0d=%h",
                             write_count + 1,
                             debug_wb_pc,
                             debug_wb_rf_wnum,
                             debug_wb_rf_wdata);
                end

                // 最后一项正确后给出与官方测试相同的通过提示。
                if (write_count == 21) begin
                    $display("==================================================");
                    $display("Accepted");
                    $display("All 22 register write-back results are correct.");
                    $display("==================================================");
                    $finish;
                end

                write_count <= write_count + 1;
            end

            // 正常单周期 CPU 只需几十个周期。200 周期仍未完成即视为超时。
            if (cycle_count >= 200) begin
                $display("TIMEOUT: only %0d/22 expected writes were observed",
                         write_count);
                $finish;
            end
        end
    end

endmodule

