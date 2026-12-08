`include "cpu.h"

// 五段流水线处理器顶层模块
module cpu (
    input  wire        clk,                 
    input  wire        resetn,             

    // 指令存储器接口
    output wire        inst_sram_en,        // 指令存储器读使能
    output wire [31:0] inst_sram_addr,      // 指令存储器读地址
    input  wire [31:0] inst_sram_rdata,     // 指令存储器读出的数据

    // 数据存储器接口
    output wire        data_sram_en,        // 数据存储器读/写使能
    output wire [ 3:0] data_sram_wen,       // 数据存储器写使能
    output wire [31:0] data_sram_addr,      // 数据存储器读/写地址
    output wire [31:0] data_sram_wdata,     // 写入数据存储器的数据
    input  wire [31:0] data_sram_rdata,     // 数据存储器读出的数据

    // 供自动测试环境进行检查的 debug 接口
    output wire [31:0] debug_wb_pc,         // 当前写回指令的 PC
    output wire        debug_wb_rf_wen,     // 当前通用寄存器组写使能
    output wire [ 4:0] debug_wb_rf_wnum,    // 当前写回的寄存器编号
    output wire [31:0] debug_wb_rf_wdata    // 当前写回的数据
);

  // 复位信号转换：外部 resetn 为低有效，内部统一使用高有效的 reset
  reg reset;
  always @(posedge clk) reset <= ~resetn;

  // ============ 流水线级间信号声明 ============

  // IF 段
  wire if_to_id_valid;
  wire [`IF_TO_ID_BUS_WIDTH-1:0] if_to_id_bus;

  // ID 段
  wire id_allow_in;
  wire id_to_exe_valid;
  wire [`ID_TO_EXE_BUS_WIDTH-1:0] id_to_exe_bus;
  wire [`ID_TO_IF_BUS_WIDTH-1:0] id_to_if_bus;

  // EXE 段
  wire exe_allow_in;
  wire exe_to_mem_valid;
  wire exe_valid;
  wire [`BYPASS_BUS_WIDTH-1:0] exe_to_id_bypass_bus;
  wire exe_is_load;
  wire [`EXE_TO_MEM_BUS_WIDTH-1:0] exe_to_mem_bus;

  // MEM 段
  wire mem_allow_in;
  wire mem_to_wb_valid;
  wire mem_valid;
  wire [`BYPASS_BUS_WIDTH-1:0] mem_to_id_bypass_bus;
  wire [`MEM_TO_WB_BUS_WIDTH-1:0] mem_to_wb_bus;

  // WB 段
  wire wb_allow_in;
  wire [`WB_TO_ID_BUS_WIDTH-1:0] wb_to_id_bus;
  wire wb_valid;

  // ============ 各流水段例化 ============

  // 取指段（IF）
  if_stage if_stage (
      .clk               (clk),
      .reset             (reset),
      .id_allow_in       (id_allow_in),
      .if_to_id_valid    (if_to_id_valid),
      .if_to_id_bus      (if_to_id_bus),
      .id_to_if_bus      (id_to_if_bus),
      .inst_sram_en      (inst_sram_en),
      .inst_sram_addr    (inst_sram_addr),
      .inst_sram_rdata   (inst_sram_rdata)
  );

  // 译码段（ID），同时完成冒险检测与数据定向
  id_stage id_stage (
      .clk                 (clk),
      .reset               (reset),
      .id_allow_in         (id_allow_in),
      .if_to_id_valid      (if_to_id_valid),
      .exe_allow_in        (exe_allow_in),
      .id_to_exe_valid     (id_to_exe_valid),
      .exe_valid           (exe_valid),
      .exe_to_id_bypass_bus(exe_to_id_bypass_bus),
      .exe_is_load         (exe_is_load),
      .mem_valid           (mem_valid),
      .mem_to_id_bypass_bus(mem_to_id_bypass_bus),
      .wb_valid            (wb_valid),
      .if_to_id_bus        (if_to_id_bus),
      .id_to_exe_bus       (id_to_exe_bus),
      .id_to_if_bus        (id_to_if_bus),
      .wb_to_id_bus        (wb_to_id_bus)
  );

  // 执行段（EXE），完成 ALU 运算并发出数据存储器访问
  exe_stage exe_stage (
      .clk                 (clk),
      .reset               (reset),
      .exe_allow_in        (exe_allow_in),
      .id_to_exe_valid     (id_to_exe_valid),
      .mem_allow_in        (mem_allow_in),
      .exe_to_mem_valid    (exe_to_mem_valid),
      .exe_valid           (exe_valid),
      .exe_to_id_bypass_bus(exe_to_id_bypass_bus),
      .exe_is_load         (exe_is_load),
      .id_to_exe_bus       (id_to_exe_bus),
      .exe_to_mem_bus      (exe_to_mem_bus),
      .data_sram_en        (data_sram_en),
      .data_sram_wen       (data_sram_wen),
      .data_sram_addr      (data_sram_addr),
      .data_sram_wdata     (data_sram_wdata)
  );

  // 访存段（MEM），取回数据存储器的读出数据
  mem_stage mem_stage (
      .clk                 (clk),
      .reset               (reset),
      .mem_allow_in        (mem_allow_in),
      .exe_to_mem_valid    (exe_to_mem_valid),
      .wb_allow_in         (wb_allow_in),
      .mem_to_wb_valid     (mem_to_wb_valid),
      .mem_valid           (mem_valid),
      .mem_to_id_bypass_bus(mem_to_id_bypass_bus),
      .exe_to_mem_bus      (exe_to_mem_bus),
      .mem_to_wb_bus       (mem_to_wb_bus),
      .data_sram_rdata     (data_sram_rdata)
  );

  // 写回段（WB），写回寄存器并输出 debug 信息
  wb_stage wb_stage (
      .clk             (clk),
      .reset           (reset),
      .wb_allow_in     (wb_allow_in),
      .mem_to_wb_valid (mem_to_wb_valid),
      .wb_valid        (wb_valid),
      .mem_to_wb_bus   (mem_to_wb_bus),
      .wb_to_id_bus    (wb_to_id_bus),
      .debug_wb_pc     (debug_wb_pc),
      .debug_wb_rf_wen (debug_wb_rf_wen),
      .debug_wb_rf_wnum(debug_wb_rf_wnum),
      .debug_wb_rf_wdata(debug_wb_rf_wdata)
  );

endmodule
