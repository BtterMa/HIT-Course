`include "cpu.h"

// 译码段（ID）骨架 → 译码 → 控制 → 冒险 → 定向 → 分支
//       1) 对指令进行译码，生成各控制信号；
//       2) 读取寄存器堆，取出操作数；
//       3) 检测数据冲突（冒险），实现暂停（stall）与定向（bypass/forward）；
//       4) 生成分支跳转信息送给 IF 段。
module id_stage (
    input clk,
    input reset,

    // 流水线控制
    output id_allow_in,        // ID 段允许 IF 段送入数据
    input  if_to_id_valid,     // IF -> ID 数据有效信号
    input  exe_allow_in,       // 下游 EXE 段允许 ID 段送入数据
    output id_to_exe_valid,    // ID -> EXE 数据有效信号

    // 冒险检测 && 数据定向
    input exe_valid,                                // EXE 段有效
    input [`BYPASS_BUS_WIDTH-1:0] exe_to_id_bypass_bus, // EXE 段定向数据
    input exe_is_load,                              // EXE 段当前是否为 load 指令
    input mem_valid,                                // MEM 段有效
    input [`BYPASS_BUS_WIDTH-1:0] mem_to_id_bypass_bus, // MEM 段定向数据
    input wb_valid,                                 // WB 段有效

    // 来自 IF 段的总线
    input [`IF_TO_ID_BUS_WIDTH-1:0] if_to_id_bus,

    // 送往 EXE 段的总线
    output [`ID_TO_EXE_BUS_WIDTH-1:0] id_to_exe_bus,

    // 送往 IF 段的总线（分支跳转信息）
    output [`ID_TO_IF_BUS_WIDTH-1:0] id_to_if_bus,

    // 来自 WB 段的总线（寄存器堆写回）
    input [`WB_TO_ID_BUS_WIDTH-1:0] wb_to_id_bus
);

  // 流水段间寄存器
  reg [`IF_TO_ID_BUS_WIDTH-1:0] id_reg;
  wire [31:0] id_pc;
  wire [31:0] id_inst;
  wire [31:0] id_predicted_next_pc;
  assign {id_pc, id_inst, id_predicted_next_pc} = id_reg;

  // 来自 WB 段的寄存器堆写回信息
  wire        wb_rf_we;
  wire [ 4:0] wb_rf_waddr;
  wire [31:0] wb_rf_wdata;
  assign {wb_rf_we, wb_rf_waddr, wb_rf_wdata} = wb_to_id_bus;

  // 送往 EXE 段的总线
  wire [31:0] rj_value;      // 第一操作数（经过定向）
  wire [31:0] rkd_value;     // 第二操作数（经过定向）
  wire [31:0] imm;           // 立即数
  wire [12:0] alu_op;        // ALU 操作码
  wire        src1_is_pc;    // 第一操作数是否为 PC
  wire        src2_is_imm;   // 第二操作数是否为立即数
  wire        res_from_mem;  // 结果是否来自存储器（load）
  wire        reg_we;        // 寄存器写使能
  wire        mem_en;        // 存储器访问使能
  wire [ 3:0] mem_we;        // 存储器写使能
  wire [ 4:0] reg_waddr;     // 写回寄存器编号
  assign id_to_exe_bus = {
    id_pc,
    rj_value,
    rkd_value,
    imm,
    alu_op,
    src1_is_pc,
    src2_is_imm,
    res_from_mem,
    reg_we,
    mem_en,
    mem_we,
    reg_waddr
  };

  // 送往 IF 段的总线（分支跳转信息）
  wire        br_taken;        // 分支是否发生
  wire [31:0] br_target;       // 分支目标地址
  wire        br_taken_cancel; // 分支取消信号
  wire is_branch;
  wire is_unconditional;
  wire id_fire;
  //！！！确定实际上下一条地址
  wire [31:0] actual_next_pc = br_taken ? br_target : id_pc + 32'd4;
  assign id_to_if_bus = {br_taken_cancel, actual_next_pc,
                        id_fire && is_branch, id_pc, br_target,
                        br_taken, is_unconditional};

  
  reg [31:0] branch_count, branch_correct_count;
  reg [31:0] conditional_count, conditional_correct_count;
  always @(posedge clk) begin
    if (reset) begin
      branch_count <= 0;
      branch_correct_count <= 0;
      conditional_count <= 0;
      conditional_correct_count <= 0;
    end else if (id_fire && is_branch) begin
      branch_count <= branch_count + 1;
      if (!br_taken_cancel) branch_correct_count <= branch_correct_count + 1;
      if (!is_unconditional) begin
        conditional_count <= conditional_count + 1;
        if (!br_taken_cancel) conditional_correct_count <= conditional_correct_count + 1;
      end
    end
  end

  // 流水线控制
  reg  id_valid;
  wire id_ready_go;

  // 当冒险时 id_ready_go 为 0，阻止指令前进
  assign id_allow_in = !id_valid || (id_ready_go && exe_allow_in);
  assign id_to_exe_valid = id_valid && id_ready_go;

  always @(posedge clk) begin
    if (reset) begin
      id_valid <= 1'b0;
    end else if (br_taken_cancel) begin
      id_valid <= 1'b0;
    end else if (id_allow_in) begin
      id_valid <= if_to_id_valid;
    end
  end

  always @(posedge clk) begin
    if (id_allow_in && if_to_id_valid) begin
      id_reg <= if_to_id_bus;
    end
  end

  // 旁路总线解析
  wire        exe_rf_we;
  wire [ 4:0] exe_rf_waddr;
  wire [31:0] exe_rf_wdata;
  assign {exe_rf_we, exe_rf_waddr, exe_rf_wdata} = exe_to_id_bypass_bus;
  wire        mem_rf_we;
  wire [ 4:0] mem_rf_waddr;
  wire [31:0] mem_rf_wdata;
  assign {mem_rf_we, mem_rf_waddr, mem_rf_wdata} = mem_to_id_bypass_bus;

  // 内部信号
  wire        dst_is_r1;
  wire        src_reg_is_rd;
  wire [31:0] br_offs;
  wire [31:0] jirl_offs;

  // 指令各字段
  wire [ 5:0] op_31_26;
  wire [ 3:0] op_25_22;
  wire [ 1:0] op_21_20;
  wire [ 4:0] op_19_15;
  wire [ 4:0] rd;
  wire [ 4:0] rj;
  wire [ 4:0] rk;
  wire [11:0] i12;
  wire [19:0] i20;
  wire [15:0] i16;
  wire [25:0] i26;

  // 各字段的译码输出（独热码）
  wire [63:0] op_31_26_d;
  wire [15:0] op_25_22_d;
  wire [ 3:0] op_21_20_d;
  wire [31:0] op_19_15_d;

  // 各指令的译码标志
  wire        inst_add_w;
  wire        inst_sub_w;
  wire        inst_slt;
  wire        inst_sltu;
  wire        inst_nor;
  wire        inst_and;
  wire        inst_or;
  wire        inst_xor;
  wire        inst_slli_w;
  wire        inst_srli_w;
  wire        inst_srai_w;
  wire        inst_addi_w;
  wire        inst_ld_w;
  wire        inst_st_w;
  wire        inst_jirl;
  wire        inst_b;
  wire        inst_bl;
  wire        inst_beq;
  wire        inst_bne;
  wire        inst_lu12i_w;
  wire        inst_mul_w;   // mul.w 乘法（新增）
  wire        inst_ori;     // ori   立即数按位或（新增）
  wire        inst_slti;    // slti  立即数有符号小于比较（新增）

  // 立即数类型选择
  wire        need_ui5;
  wire        need_si12;
  wire        need_ui12;    // 无符号 12 位立即数（ori 使用，新增）
  wire        need_si16;
  wire        need_si20;
  wire        need_si26;
  wire        src2_is_4;

  // 寄存器堆接口
  wire [ 4:0] rf_raddr1;
  wire [31:0] rf_rdata1;
  wire [ 4:0] rf_raddr2;
  wire [31:0] rf_rdata2;
  wire        rf_we;
  wire [ 4:0] rf_waddr;
  wire [31:0] rf_wdata;

  assign is_branch = inst_beq | inst_bne | inst_b | inst_bl | inst_jirl;
  assign is_unconditional = inst_b | inst_bl | inst_jirl;
  assign id_fire = id_valid && id_ready_go && exe_allow_in && !reset;//！！！判断这一拍能否正确处理这指令

  // ============ ID 段译码 ============
  assign op_31_26 = id_inst[31:26];
  assign op_25_22 = id_inst[25:22];
  assign op_21_20 = id_inst[21:20];
  assign op_19_15 = id_inst[19:15];
  assign rd       = id_inst[4:0];
  assign rj       = id_inst[9:5];
  assign rk       = id_inst[14:10];
  assign i12      = id_inst[21:10];
  assign i20      = id_inst[24:5];
  assign i16      = id_inst[25:10];
  assign i26      = {id_inst[9:0], id_inst[25:10]};

  // 字段译码器（独热码）
  decoder_6_64 u_dec0 (
      .in (op_31_26),
      .out(op_31_26_d)
  );
  decoder_4_16 u_dec1 (
      .in (op_25_22),
      .out(op_25_22_d)
  );
  decoder_2_4 u_dec2 (
      .in (op_21_20),
      .out(op_21_20_d)
  );
  decoder_5_32 u_dec3 (
      .in (op_19_15),
      .out(op_19_15_d)
  );

  // R 型算术逻辑指令：op_31_26=0x00，op_25_22=0x0，op_21_20=0x1，用 op_19_15 区分
  assign inst_add_w = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h00];
  assign inst_sub_w = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h02];
  assign inst_slt   = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h04];
  assign inst_sltu  = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h05];
  assign inst_nor   = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h08];
  assign inst_and   = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h09];
  assign inst_or    = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0a];
  assign inst_xor   = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h0b];
  assign inst_mul_w = op_31_26_d[6'h00] & op_25_22_d[4'h0] & op_21_20_d[2'h1] & op_19_15_d[5'h18]; // mul.w

  // 移位指令：op_31_26=0x00，op_25_22=0x1，op_21_20=0x0
  assign inst_slli_w = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h01];
  assign inst_srli_w = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h09];
  assign inst_srai_w = op_31_26_d[6'h00] & op_25_22_d[4'h1] & op_21_20_d[2'h0] & op_19_15_d[5'h11];

  // 立即数指令（op_31_26 均为 0x00，用 op_25_22 区分）
  assign inst_addi_w = op_31_26_d[6'h00] & op_25_22_d[4'ha];  // addi.w
  assign inst_ori    = op_31_26_d[6'h00] & op_25_22_d[4'he];  // ori：0x039e0001 -> [31:26]=0x00,[25:22]=0xe
  assign inst_slti   = op_31_26_d[6'h00] & op_25_22_d[4'h8];  // slti：0x02048441 -> [31:26]=0x00,[25:22]=0x8

  // 访存指令
  assign inst_ld_w = op_31_26_d[6'h0a] & op_25_22_d[4'h2];
  assign inst_st_w = op_31_26_d[6'h0a] & op_25_22_d[4'h6];

  // 跳转指令
  assign inst_jirl    = op_31_26_d[6'h13];
  assign inst_b       = op_31_26_d[6'h14];
  assign inst_bl      = op_31_26_d[6'h15];
  assign inst_beq     = op_31_26_d[6'h16];
  assign inst_bne     = op_31_26_d[6'h17];
  assign inst_lu12i_w = op_31_26_d[6'h05] & ~id_inst[25];

  // ALU 操作码生成
  assign alu_op[0]  = inst_add_w | inst_addi_w | inst_ld_w | inst_st_w | inst_jirl | inst_bl; // add
  assign alu_op[1]  = inst_sub_w;                    // sub
  assign alu_op[2]  = inst_slt | inst_slti;          // slt / slti（有符号小于比较）
  assign alu_op[3]  = inst_sltu;                     // sltu
  assign alu_op[4]  = inst_and;                      // and
  assign alu_op[5]  = inst_nor;                      // nor
  assign alu_op[6]  = inst_or | inst_ori;            // or / ori（按位或）
  assign alu_op[7]  = inst_xor;                      // xor
  assign alu_op[8]  = inst_slli_w;                   // sll
  assign alu_op[9]  = inst_srli_w;                   // srl
  assign alu_op[10] = inst_srai_w;                   // sra
  assign alu_op[11] = inst_lu12i_w;                  // lui
  assign alu_op[12] = inst_mul_w;                    // mul.w（乘法）

  // 立即数类型选择
  assign need_ui5  = inst_slli_w | inst_srli_w | inst_srai_w;
  assign need_si12 = inst_addi_w | inst_ld_w | inst_st_w | inst_slti; // 符号扩展 12 位
  assign need_ui12 = inst_ori;                                        // 无符号 12 位
  assign need_si16 = inst_jirl | inst_beq | inst_bne;
  assign need_si20 = inst_lu12i_w;
  assign need_si26 = inst_b | inst_bl;
  assign src2_is_4 = inst_jirl | inst_bl;

  // 立即数生成：ori 零扩展，其余符号扩展
  assign imm = src2_is_4 ? 32'h4 : need_si20 ? {i20[19:0], 12'b0} :
               need_ui12 ? {20'b0, i12[11:0]} : {{20{i12[11]}}, i12[11:0]};

  assign br_offs = need_si26 ? {{4{i26[25]}}, i26[25:0], 2'b0} : {{14{i16[15]}}, i16[15:0], 2'b0};

  assign jirl_offs = {{14{i16[15]}}, i16[15:0], 2'b0};

  // st.w / beq / bne 的第二操作数寄存器是 rd 而非 rk
  assign src_reg_is_rd = inst_beq | inst_bne | inst_st_w;

  // jirl / bl 的第一操作数是 PC
  assign src1_is_pc = inst_jirl | inst_bl;

  // 第二操作数为立即数的指令
  assign src2_is_imm = inst_slli_w |
                       inst_srli_w |
                       inst_srai_w |
                       inst_addi_w |
                       inst_ld_w   |
                       inst_st_w   |
                       inst_lu12i_w|
                       inst_ori    |
                       inst_slti   |
                       inst_jirl   |
                       inst_bl     ;

  assign res_from_mem = inst_ld_w;
  assign dst_is_r1 = inst_bl;
  assign reg_waddr = dst_is_r1 ? 5'd1 : rd;
  // 写回寄存器：排除 st/branch，且写 r0 时禁止（r0 恒为 0）
  assign reg_we = id_valid && (~inst_st_w & ~inst_beq & ~inst_bne & ~inst_b) && |(reg_waddr);

  assign mem_en = inst_ld_w || inst_st_w;
  assign mem_we = {4{inst_st_w}};

  // 寄存器堆读地址：src1 读 rj，src2 按指令读 rd 或 rk
  assign rf_raddr1 = rj;
  assign rf_raddr2 = src_reg_is_rd ? rd : rk;
  regfile u_regfile (
      .clk   (clk),
      .raddr1(rf_raddr1),
      .rdata1(rf_rdata1),
      .raddr2(rf_raddr2),
      .rdata2(rf_rdata2),
      .we    (rf_we),
      .waddr (rf_waddr),
      .wdata (rf_wdata)
  );

  // 分支判断：比较两个操作数,！！！判断实际上是否跳转
  wire rj_eq_rd = (rj_value == rkd_value);
  assign br_taken = id_valid && ( inst_beq  &&  rj_eq_rd
                   || inst_bne  && !rj_eq_rd
                   || inst_jirl
                   || inst_bl
                   || inst_b
                  ) && id_ready_go;
  assign br_target = (inst_beq || inst_bne || inst_bl || inst_b) ? (id_pc + br_offs) :
      /*inst_jirl*/ (rj_value + jirl_offs);

  // 寄存器堆写回信号直接来自 WB 段
  assign rf_we    = wb_valid && wb_rf_we && !reset;
  assign rf_waddr = wb_rf_waddr;
  assign rf_wdata = wb_rf_wdata;

  // ============ 冒险检测 ============
  // 是否使用第一操作数寄存器（rj）
  wire use_rf_rdata1 = id_valid && (!inst_lu12i_w && !inst_b && !inst_bl);
  // 是否使用第二操作数寄存器（rk/rd）
  wire use_rf_rdata2 = id_valid && (
      inst_add_w ||
      inst_sub_w ||
      inst_slt   ||
      inst_sltu  ||
      inst_nor   ||
      inst_and   ||
      inst_or    ||
      inst_xor   ||
      inst_st_w  ||
      inst_beq   ||
      inst_bne   ||
      inst_mul_w    // mul.w 使用 rk 作为第二操作数
    );

  // 仅 load-use 冲突（EXE 段为 load 且要读的寄存器尚未写回）需要暂停，
  // 其余冲突均由定向解决。
  wire rf_rdata1_hazard = use_rf_rdata1 && (
    (exe_valid && exe_is_load && exe_rf_we && (rf_raddr1 == exe_rf_waddr))
  );
  wire rf_rdata2_hazard = use_rf_rdata2 && (
    (exe_valid && exe_is_load && exe_rf_we && (rf_raddr2 == exe_rf_waddr))
  );
  assign id_ready_go = !rf_rdata1_hazard && !rf_rdata2_hazard;

  //！！！判断是否还需要纠错
  assign br_taken_cancel = id_fire && (id_predicted_next_pc != actual_next_pc);

  // ============ 数据定向 ============
  // 优先级：EXE > MEM > WB > 寄存器堆
  assign rj_value =
    (exe_valid && exe_rf_we && (rf_raddr1 == exe_rf_waddr)) ? exe_rf_wdata :
    (mem_valid && mem_rf_we && (rf_raddr1 == mem_rf_waddr)) ? mem_rf_wdata :
    (wb_valid  && wb_rf_we  && (rf_raddr1 == wb_rf_waddr))  ? wb_rf_wdata :
    rf_rdata1;

  assign rkd_value =
    (exe_valid && exe_rf_we && (rf_raddr2 == exe_rf_waddr)) ? exe_rf_wdata :
    (mem_valid && mem_rf_we && (rf_raddr2 == mem_rf_waddr)) ? mem_rf_wdata :
    (wb_valid  && wb_rf_we  && (rf_raddr2 == wb_rf_waddr))  ? wb_rf_wdata :
    rf_rdata2;

  // ============ 仅用于 debug============
  // 该级没有有效指令时输出高阻(z)，在波形中即显示为"空泡"
  wire [31:0] d_id_pc = id_valid ? id_pc : 32'hz;

endmodule
