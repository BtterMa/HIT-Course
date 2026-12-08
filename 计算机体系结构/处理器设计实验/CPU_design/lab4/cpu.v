`timescale 1ns / 1ps

// =============================================================================
// 实验四：单周期 LA32R CPU
// =============================================================================
//
// 本文件包含一个完整的单周期 CPU，以及它使用的五个子模块：
//
//   1. cpu          ：CPU 顶层，连接取指、译码、执行、访存、写回等数据通路
//   2. cpu_decoder  ：指令译码器，根据指令产生各类控制信号
//   3. cpu_imm_gen  ：立即数生成器，对不同格式的立即数进行扩展和拼接
//   4. cpu_alu      ：算术逻辑单元，完成加、减、比较、或、异或和左移
//   5. cpu_mul      ：乘法器，完成 mul.w 指令
//   6. cpu_regfile  ：32×32 位寄存器堆，具有两个读端口和一个写端口
//
// “单周期”的含义：
//   每条指令在一个时钟周期内完成以下所有组合逻辑过程：
//
//     PC -> 取指 -> 译码 -> 读寄存器 -> ALU/乘法 -> 访存 -> 选择写回数据
//
//   在周期末的时钟上升沿：
//     1. PC 更新为下一条指令地址；
//     2. 如果当前指令需要写寄存器，则将结果写入寄存器堆；
//     3. 如果当前指令是 st.w，则外部数据存储器完成写入。
//
// 本 CPU 支持以下 12 条指令：
//   add.w、sub.w、xor、mul.w、slli.w、slti、addi.w、ori、
//   ld.w、st.w、b、bne。
//
// 注意：指令存储器和数据存储器并不在本文件中实现，而是由官方
// soc_top 提供。本 CPU 通过 SRAM 风格接口访问它们。
// =============================================================================
module cpu(
    // ---------------------------- 时钟与复位 ----------------------------
    input clk,
    // 低电平有效复位。resetn=0 时 CPU 处于复位状态。
    input resetn,

    // -------------------------- 指令存储器接口 --------------------------
    // 指令存储器使能。本设计始终需要取指，因此固定为 1。
    output inst_sram_en,
    // 指令存储器读地址，即当前 PC。
    output [31:0] inst_sram_addr,
    // 从指令存储器读出的 32 位指令。
    input  [31:0] inst_sram_rdata,

    // -------------------------- 数据存储器接口 --------------------------
    // 数据存储器使能，仅 ld.w 或 st.w 时有效。
    output data_sram_en,
    // 四位字节写使能，每一位控制 32 位数据中的一个字节：
    // 4'b0000 表示不写（读取）；4'b1111 表示写入完整的 32 位字。
    output [3:0] data_sram_wen,
    // 数据存储器地址，由 ALU 计算得到：基址寄存器 + 有符号偏移量。
    output [31:0] data_sram_addr,
    // 写入数据存储器的数据。执行 st.w 时来自第二个寄存器读端口。
    output [31:0] data_sram_wdata,
    // 从数据存储器读取的数据。执行 ld.w 时将其写回目的寄存器。
    input  [31:0] data_sram_rdata,

    // ---------------------------- 调试接口 ------------------------------
    // 官方验证环境通过这些信号观察 CPU 的寄存器写回行为。
    // 当前发生寄存器写回时，输出产生这次写回的指令 PC。
    output [31:0] debug_wb_pc,
    // 寄存器写回有效信号。
    output debug_wb_rf_wen,
    // 本次写回的目的寄存器编号。
    output [4:0] debug_wb_rf_wnum,
    // 本次写回的数据。
    output [31:0] debug_wb_rf_wdata
);

    // ---------------------------------------------------------------------
    // 1. PC 与取指
    reg [31:0] pc;
    // CPU 每个周期都要读取一条指令，因此取指使能恒为 1。
    assign inst_sram_en = 1'b1;
    // 使用当前 PC 作为指令存储器地址。
    assign inst_sram_addr = pc;

    // ---------------------------------------------------------------------
    // 2. 译码器输出的控制信号
    // 两个寄存器堆读地址。
    wire [4:0] rf_raddr1;
    wire [4:0] rf_raddr2;
    // 译码器产生的寄存器写使能（尚未考虑复位和 r0 保护）。
    wire dec_rf_we;
    // 目的寄存器地址。
    wire [4:0] rf_waddr;
    // ALU 第二操作数选择：1 选择立即数，0 选择寄存器读数据 2。
    wire use_imm;
    // 立即数格式选择信号，告诉立即数生成器应该怎样扩展指令中的立即数。
    wire [2:0] imm_sel;
    // 12 位独热 ALU 操作码，每一位对应一种 ALU 运算。
    wire [11:0] alu_op;
    // 译码器产生的数据存储器使能和四位写掩码。
    wire dec_mem_en;
    wire [3:0] dec_mem_we;
    // 写回数据是否来自数据存储器；ld.w 时为 1。
    wire res_from_mem;
    // 写回数据是否来自乘法器；mul.w 时为 1。
    wire use_mul;
    // 无条件分支 b 和条件分支 bne 的识别信号。
    wire branch_b;
    wire branch_bne;
    // 非法/不支持指令标志。本实验没有异常处理，因此只保留用于观察。
    wire invalid;

    // 实例化指令译码器。它只包含组合逻辑，指令变化后控制信号随之变化。
    cpu_decoder u_decoder(
        .inst(inst_sram_rdata),
        .rf_raddr1(rf_raddr1), .rf_raddr2(rf_raddr2),
        .rf_we(dec_rf_we), .rf_waddr(rf_waddr),
        .use_imm(use_imm), .imm_sel(imm_sel), .alu_op(alu_op),
        .mem_en(dec_mem_en), .mem_we(dec_mem_we),
        .res_from_mem(res_from_mem), .use_mul(use_mul),
        .branch_b(branch_b), .branch_bne(branch_bne),
        .invalid(invalid)
    );

    // 3. 寄存器堆
    // 两个读端口的数据。
    wire [31:0] rf_rdata1;
    wire [31:0] rf_rdata2;
    // 经过复位和零号寄存器保护后的最终写使能。
    wire rf_write_en;
    // 最终选择出的写回数据。
    wire [31:0] rf_write_data;

    // 在时钟上升沿写入。
    cpu_regfile u_regfile(
        .clk(clk),
        .raddr1(rf_raddr1), .rdata1(rf_rdata1),
        .raddr2(rf_raddr2), .rdata2(rf_rdata2),
        .we(rf_write_en), .waddr(rf_waddr), .wdata(rf_write_data)
    );

    // 4. 立即数生成、ALU 与乘法器
    // 扩展为 32 位后的立即数。
    wire [31:0] immediate;
    // ALU 的第二操作数。
    wire [31:0] alu_src2;
    // ALU 和乘法器的运算结果。
    wire [31:0] alu_result;
    wire [31:0] mul_result;

    // 根据 imm_sel 生成对应格式的立即数。
    cpu_imm_gen u_imm_gen(
        .inst(inst_sram_rdata), .imm_sel(imm_sel), .immediate(immediate)
    );

    // 寄存器型指令选择 rf_rdata2，立即数型/访存指令选择 immediate。
    assign alu_src2 = use_imm ? immediate : rf_rdata2;

    // ALU 的第一个操作数始终来自 rj，第二个操作数由上面的多路选择器决定。
    cpu_alu u_alu(
        .alu_op(alu_op), .src1(rf_rdata1),
        .src2(alu_src2), .result(alu_result)
    );

    // mul.w 的两个操作数都来自寄存器，所以乘法器直接使用两个读端口。
    cpu_mul u_mul(
        .src1(rf_rdata1), .src2(rf_rdata2), .result(mul_result)
    );

    // 5. 分支判断与下一条 PC 计算
    wire branch_taken;
    wire [31:0] branch_target;
    wire [31:0] next_pc;

    // bne 指令比较 rj 和 rd；译码器已把它们送到两个读端口。
    assign branch_taken = branch_b | (branch_bne & (rf_rdata1 != rf_rdata2));

    // LA32R 分支目标地址以当前指令 PC 为基准。
    // immediate 已经在立即数生成器中完成符号扩展和左移两位。
    assign branch_target = pc + immediate;

    // 跳转成立时选择目标地址，否则顺序执行下一条 4 字节指令。
    assign next_pc = branch_taken ? branch_target : (pc + 32'd4);

    // PC 是顶层数据通路中的时序元件。
    always @(posedge clk) begin
        if (!resetn)
            pc <= 32'h0000_0000;
        else
            pc <= next_pc;
    end

    // ---------------------------------------------------------------------
    // 6. 数据存储器接口
    // 数据存储器由官方 soc_top 提供，
    assign data_sram_en = resetn && dec_mem_en;

    // ld.w：dec_mem_we=0000，只读取而不写入。
    // st.w：dec_mem_we=1111，写入全部四个字节。
    // 非访存指令把写使能强制为 0000。
    assign data_sram_wen = data_sram_en ? dec_mem_we : 4'b0000;

    // ld.w/st.w 的有效地址都由 ALU 计算
    assign data_sram_addr = data_sram_en ? alu_result : 32'b0;

    // st.w 的待写数据来自 rd 字段指定的寄存器；译码器已令 raddr2=rd。
    assign data_sram_wdata = data_sram_en ? rf_rdata2 : 32'b0;

    // ---------------------------------------------------------------------
    // 7. 写回阶段
    // ---------------------------------------------------------------------
    // 写回来源共有三种：
    //   ld.w  -> 数据存储器读数据
    //   mul.w -> 乘法器低 32 位结果
    //   其他会写寄存器的指令 -> ALU 结果
    // 条件运算符从左向右具有优先级，不过译码正确时这两个选择信号不会同时为 1。
    assign rf_write_data = res_from_mem ? data_sram_rdata :
                           use_mul       ? mul_result       : alu_result;

    // 复位时禁止写寄存器；同时禁止向 r0 写入，以保证 r0 恒为零。
    assign rf_write_en = resetn && dec_rf_we && (rf_waddr != 5'b0);

    // ---------------------------------------------------------------------
    // 8. 官方验证使用的写回调试接口
    // ---------------------------------------------------------------------
    // 只有真正发生寄存器写回时才输出有效信息；否则输出全零，便于测试模块判断。
    assign debug_wb_pc = rf_write_en ? pc : 32'b0;
    assign debug_wb_rf_wen = rf_write_en;
    assign debug_wb_rf_wnum = rf_write_en ? rf_waddr : 5'b0;
    assign debug_wb_rf_wdata = rf_write_en ? rf_write_data : 32'b0;

endmodule


// =============================================================================
// 指令译码器
// 译码器的输入是当前 32 位指令，输出是控制整个 CPU 数据通路的信号。
module cpu_decoder(
    input [31:0] inst,
    output [4:0] rf_raddr1,
    output [4:0] rf_raddr2,
    output rf_we,
    output [4:0] rf_waddr,
    output use_imm,
    output [2:0] imm_sel,
    output [11:0] alu_op,
    output mem_en,
    output [3:0] mem_we,
    output res_from_mem,
    output use_mul,
    output branch_b,
    output branch_bne,
    output invalid
);

    // imm_sel 的编码。这里的编码不是指令集规定。
    // IMM_NONE：当前指令不使用立即数。
    // IMM_UI5 ：5 位无符号立即数，供 slli.w 使用。
    // IMM_SI12：12 位有符号立即数，供 slti/addi.w/ld.w/st.w 使用。
    // IMM_UI12：12 位无符号立即数，供 ori 使用。
    // IMM_OFFS16/26：分支指令的有符号偏移量。
    localparam IMM_NONE   = 3'd0;
    localparam IMM_UI5    = 3'd1;
    localparam IMM_SI12   = 3'd2;
    localparam IMM_UI12   = 3'd3;
    localparam IMM_OFFS16 = 3'd4;
    localparam IMM_OFFS26 = 3'd5;

    wire [4:0] rd = inst[4:0];    // 通常为目的寄存器，st.w/bne 中也是源寄存器
    wire [4:0] rj = inst[9:5];    // 第一个源寄存器
    wire [4:0] rk = inst[14:10];  // 三寄存器指令的第二个源寄存器

    // 每个 inst_xxx 都是独热识别信号：当前是该指令时为 1，否则为 0。
    wire inst_add_w  = (inst[31:15] == 17'h00020);
    wire inst_sub_w  = (inst[31:15] == 17'h00022);
    wire inst_xor    = (inst[31:15] == 17'h0002b);
    wire inst_mul_w  = (inst[31:15] == 17'h00038);
    wire inst_slli_w = (inst[31:15] == 17'h00081);
    wire inst_slti   = (inst[31:22] == 10'h008);
    wire inst_addi_w = (inst[31:22] == 10'h00a);
    wire inst_ori    = (inst[31:22] == 10'h00e);
    wire inst_ld_w   = (inst[31:22] == 10'h0a2);
    wire inst_st_w   = (inst[31:22] == 10'h0a6);
    wire inst_b      = (inst[31:26] ==  6'h14);
    wire inst_bne    = (inst[31:26] ==  6'h17);

    // 只要匹配任意一种支持的指令，该指令就是合法指令。
    wire valid = inst_add_w | inst_sub_w | inst_xor | inst_mul_w |
                 inst_slli_w | inst_slti | inst_addi_w | inst_ori |
                 inst_ld_w | inst_st_w | inst_b | inst_bne;
    // 除了无条件分支 b，几乎所有指令都使用 rj。
    wire reads_rj = inst_add_w | inst_sub_w | inst_xor | inst_mul_w |
                    inst_slli_w | inst_slti | inst_addi_w | inst_ori |
                    inst_ld_w | inst_st_w | inst_bne;

    // 三寄存器运算使用 rk 作为第二个源寄存器。
    wire reads_rk = inst_add_w | inst_sub_w | inst_xor | inst_mul_w;

    // st.w 和 bne 的第二个源寄存器编码在 rd 字段中：
    //   st.w 需要读取 rd，取得要写入存储器的数据；
    //   bne 需要读取 rd，与 rj 进行比较。
    wire reads_rd = inst_st_w | inst_bne;

    // 第一个读端口读取 rj；不需要读取时选择 r0，读出值自然为 0。
    assign rf_raddr1 = reads_rj ? rj : 5'b0;

    // 第二个读端口优先选择 rd（st.w/bne），否则为 rk。
    assign rf_raddr2 = reads_rd ? rd : (reads_rk ? rk : 5'b0);

    // 寄存器的指令，目的寄存器都在 rd 字段。
    assign rf_waddr = rd;

    // 运算类指令以及 ld.w 会写寄存器；st.w、b、bne 不写寄存器。
    assign rf_we = inst_add_w | inst_sub_w | inst_xor | inst_mul_w |
                   inst_slli_w | inst_slti | inst_addi_w | inst_ori |
                   inst_ld_w;
    // 以下指令的 ALU 第二操作数来自立即数。
    // 分支指令虽然也使用立即数，但它们不通过 alu_src2，而直接用 immediate 计算 PC。
    assign use_imm = inst_slli_w | inst_slti | inst_addi_w | inst_ori |
                     inst_ld_w | inst_st_w;

    // 为每条使用立即数的指令选择正确的立即数格式。
    assign imm_sel = inst_slli_w ? IMM_UI5 :
                     inst_ori    ? IMM_UI12 :
                     inst_bne    ? IMM_OFFS16 :
                     inst_b      ? IMM_OFFS26 :
                     (inst_slti | inst_addi_w | inst_ld_w | inst_st_w)
                                 ? IMM_SI12 : IMM_NONE;

    // ---------------------------------------------------------------------
    // ALU 独热操作码
    assign alu_op = ({12{inst_add_w | inst_addi_w | inst_ld_w | inst_st_w}} & 12'h001) |
                    ({12{inst_sub_w}}  & 12'h002) |
                    ({12{inst_slti}}   & 12'h004) |
                    ({12{inst_ori}}    & 12'h040) |
                    ({12{inst_xor}}    & 12'h080) |
                    ({12{inst_slli_w}} & 12'h100);

    // 只有加载和存储指令需要访问数据存储器。
    assign mem_en = inst_ld_w | inst_st_w;

    // 1111 表示 32 位数据的四个字节均允许写入。
    assign mem_we = {4{inst_st_w}};

    // ld.w 的寄存器写回数据来自存储器。
    assign res_from_mem = inst_ld_w;

    // mul.w 的写回数据来自独立乘法器。
    assign use_mul = inst_mul_w;

    // 将两种分支分别输出，顶层据此决定是否跳转。
    assign branch_b = inst_b;
    assign branch_bne = inst_bne;

    // 没有匹配上述 12 条指令中的任何一条时，invalid=1。
    assign invalid = !valid;

endmodule


// =============================================================================
// 立即数生成器
// 立即数生成器负责从指令的相应字段取出立即数，并扩展到 32 位。
module cpu_imm_gen(
    input [31:0] inst,
    input [2:0] imm_sel,
    output [31:0] immediate
);
    localparam IMM_UI5    = 3'd1;
    localparam IMM_SI12   = 3'd2;
    localparam IMM_UI12   = 3'd3;
    localparam IMM_OFFS16 = 3'd4;
    localparam IMM_OFFS26 = 3'd5;

    // slli.w零扩展
    wire [31:0] imm_ui5 = {27'b0, inst[14:10]};

    // slti/addi.w/ld.w/st.w符号扩展
    wire [31:0] imm_si12 = {{20{inst[21]}}, inst[21:10]};

    // ori零扩展
    wire [31:0] imm_ui12 = {20'b0, inst[21:10]};

    // 符号扩展并左移2位
    wire [31:0] imm_offs16 = {{14{inst[25]}}, inst[25:10], 2'b0};

    // 重组、符号扩展并左移2位
    wire [31:0] imm_offs26 = {{4{inst[9]}}, inst[9:0], inst[25:10], 2'b0};

    // 根据译码器给出的类型，从五种候选立即数中选择一种，不使用立即数的指令输出。
    assign immediate = (imm_sel == IMM_UI5)    ? imm_ui5 :
                       (imm_sel == IMM_SI12)   ? imm_si12 :
                       (imm_sel == IMM_UI12)   ? imm_ui12 :
                       (imm_sel == IMM_OFFS16) ? imm_offs16 :
                       (imm_sel == IMM_OFFS26) ? imm_offs26 : 32'b0;
endmodule


// =============================================================================
// 算术逻辑单元 ALU
// ALU 为纯组合逻辑。所有候选结果并行计算，再由独热 alu_op 选出结果。
module cpu_alu(
    input [11:0] alu_op,
    input [31:0] src1,
    input [31:0] src2,
    output [31:0] result
);
    wire [31:0] add_result = src1 + src2;
    wire [31:0] sub_result = src1 - src2;
    // 有符号小于比较：结果只能为 0 或 1。$signed 很重要
    wire [31:0] slt_result = {31'b0, ($signed(src1) < $signed(src2))};
    // 按位或和按位异或。
    wire [31:0] or_result  = src1 | src2;
    wire [31:0] xor_result = src1 ^ src2;
    // 逻辑左移
    wire [31:0] sll_result = src1 << src2[4:0];

    // 用 alu_op 的每一位把相应结果保留或清零，再将它们按位或。
    assign result = ({32{alu_op[0]}} & add_result) |
                    ({32{alu_op[1]}} & sub_result) |
                    ({32{alu_op[2]}} & slt_result) |
                    ({32{alu_op[6]}} & or_result) |
                    ({32{alu_op[7]}} & xor_result) |
                    ({32{alu_op[8]}} & sll_result);
endmodule


// =============================================================================
// 有符号乘法器
// 两个 32 位有符号数相乘理论上产生 64 位结果。LA32R 的 mul.w 只保留乘积的低 32 位。
module cpu_mul(
    input [31:0] src1,
    input [31:0] src2,
    output [31:0] result
);
    // 显式使用 $signed，保证负数按二进制补码进行有符号乘法。
    wire signed [63:0] product = $signed(src1) * $signed(src2);
    // 无论乘积是否溢出，mul.w 都只写回低 32 位。
    assign result = product[31:0];
endmodule


// =============================================================================
// 32×32 位寄存器堆
// 共 32 个通用寄存器，每个寄存器 32 位。
// 两个读端口采用异步读：地址一变化，读数据经过组合逻辑随之变化。一个写端口采用同步写：只在时钟上升沿且 we=1 时写入。
// LA32R 的 r0 必须恒为 0，因此读 r0 返回 0，写 r0 被忽略。
module cpu_regfile(
    input clk,
    input [4:0] raddr1,
    output [31:0] rdata1,
    input [4:0] raddr2,
    output [31:0] rdata2,
    input we,
    input [4:0] waddr,
    input [31:0] wdata
);
    // rf[0] 到 rf[31]，每个数组元素都是一个 32 位寄存器。
    reg [31:0] rf [31:0];

    // 同步写端口：在上升沿把 wdata 写入 rf[waddr]。
    // 再次判断 waddr!=0，构成对零号寄存器的模块内部保护。
    always @(posedge clk) begin
        if (we && (waddr != 5'b0))
            rf[waddr] <= wdata;
    end

    // 两个异步读端口。对 r0 的读取直接返回常数 0，而不依赖 rf[0] 的内容。
    assign rdata1 = (raddr1 == 5'b0) ? 32'b0 : rf[raddr1];
    assign rdata2 = (raddr2 == 5'b0) ? 32'b0 : rf[raddr2];
endmodule
