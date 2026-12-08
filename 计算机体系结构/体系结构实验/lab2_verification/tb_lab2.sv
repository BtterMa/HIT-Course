`timescale 1ns/1ps
// No vendor memory IP: reproduce the supplied SoC's synchronous SRAM ports.
module tb_lab2;
  reg clk = 0;
  always #5 clk = ~clk;
  reg resetn = 0;
  wire inst_en, data_en;
  wire [31:0] inst_addr, data_addr, data_wdata;
  wire [3:0] data_wen;
  reg [31:0] inst_rdata = 0, data_rdata = 0;
  wire [31:0] wb_pc, wb_data;
  wire wb_wen;
  wire [4:0] wb_reg;
  cpu dut (.clk(clk), .resetn(resetn),
      .inst_sram_en(inst_en), .inst_sram_addr(inst_addr),
      .inst_sram_rdata(inst_rdata),
      .data_sram_en(data_en), .data_sram_wen(data_wen),
      .data_sram_addr(data_addr), .data_sram_wdata(data_wdata),
      .data_sram_rdata(data_rdata), .debug_wb_pc(wb_pc),
      .debug_wb_rf_wen(wb_wen), .debug_wb_rf_wnum(wb_reg),
      .debug_wb_rf_wdata(wb_data));

  reg [31:0] imem [0:255];
  reg [31:0] dmem [0:511];
  reg [31:0] expected_memory [0:511];
  reg [95:0] trace [0:49999];
  reg [63:0] store_trace [0:9999];
  integer cycle, wp, sp, case_id, expected_writes, expected_stores, limit;
  integer i, run_id, fd, drain;
  reg [31:0] end_pc;
  reg active = 0;
  reg done;
  reg [95:0] expected;
  string path;

  always @(posedge clk) begin
    if (!resetn) begin
      inst_rdata <= 0;
      data_rdata <= 0;
    end else begin
      if (inst_en) begin
        if ($isunknown(inst_addr) || inst_addr[1:0] != 0 || inst_addr >= 1024)
          $fatal(1,"Bad instruction address %h",inst_addr);
        inst_rdata <= imem[inst_addr[9:2]];
      end
      if (data_en) begin
        if ($isunknown({data_addr,data_wen}) || data_addr[1:0] != 0 || data_addr >= 2048)
          $fatal(1,"Bad data address %h",data_addr);
        if (|data_wen) begin
          if (data_wen !== 4'b1111) $fatal(1,"Partial ST.W enable");
          if (!active || sp >= expected_stores) $fatal(1,"Unexpected store addr=%h",data_addr);
          if ({data_addr,data_wdata} !== store_trace[sp])
            $fatal(1,"Store mismatch case=%0d n=%0d got=%h/%h expected=%h",case_id,sp,data_addr,data_wdata,store_trace[sp]);
          dmem[data_addr[10:2]] <= data_wdata;
          sp = sp + 1;
        end else data_rdata <= dmem[data_addr[10:2]];
      end
    end
    if (active) begin
      cycle = cycle + 1;
      if ($isunknown(wb_wen)) $fatal(1,"Unknown write enable");
      if (wb_wen) begin
        if (wp >= expected_writes) $fatal(1,"Extra register write");
        expected = trace[wp];
        if ({wb_pc,wb_reg,wb_data} !== expected[68:0])
          $fatal(1,"Trace mismatch case=%0d n=%0d got pc=%h r%0d=%h expected=%h",case_id,wp,wb_pc,wb_reg,wb_data,expected);
        wp = wp + 1;
      end
      // 0/1/2 time their final register write; sorting times terminal branch.
      if ((case_id < 3 && wp == expected_writes) ||
          (case_id >= 3 && dut.wb_stage.wb_valid && wb_pc == end_pc)) begin
        if (wp != expected_writes || sp != expected_stores)
          $fatal(1,"Incomplete architectural trace");
`ifndef DISABLE_BP
        if (cycle > limit) $fatal(1,"Cycle budget exceeded: %0d > %0d",cycle,limit);
`endif
        $display("PASS case=%0d run=%0d cycles=%0d limit=%0d writes=%0d stores=%0d branches=%0d correct=%0d conditional=%0d conditional_correct=%0d",
                 case_id,run_id,cycle,limit,wp,sp,dut.id_stage.branch_count,
                 dut.id_stage.branch_correct_count,dut.id_stage.conditional_count,
                 dut.id_stage.conditional_correct_count);
        $fdisplay(fd,"%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",case_id,run_id,cycle,limit,wp,sp,
                  dut.id_stage.branch_count,dut.id_stage.branch_correct_count,
                  dut.id_stage.conditional_count,dut.id_stage.conditional_correct_count);
        active = 0;
        done = 1;
      end
      if (cycle > 50000) $fatal(1,"Watchdog expired");
    end
  end

  initial begin
    fd=$fopen("results/current.csv","w");
    $fdisplay(fd,"case,run,cycles,limit,writes,stores,branches,correct,conditional,conditional_correct");
    $readmemh("data/data.hex",dmem);
    // Repeat in reverse order without reinitializing RAM: reset the predictor.
    for (run_id=0;run_id<9;run_id=run_id+1) begin
      @(negedge clk); resetn=0; active=0;
      repeat(6) @(negedge clk);
      case_id = run_id < 5 ? run_id : 8-run_id;
      case(case_id)
`include "data/cases.vh"
      endcase
      case(case_id)
        0: limit=550;
        1,2: limit=1500;
        3: limit=15475;
        default: limit=1000;
      endcase
      path=$sformatf("data/inst%0d.hex",case_id); $readmemh(path,imem);
      path=$sformatf("data/trace%0d.hex",case_id); $readmemh(path,trace,0,expected_writes-1);
      path=$sformatf("data/stores%0d.hex",case_id); $readmemh(path,store_trace,0,expected_stores ? expected_stores-1 : 0);
      path=$sformatf("data/final%0d.hex",case_id); $readmemh(path,expected_memory);
      cycle=0; wp=0; sp=0; done=0;
      resetn=1; active=1;
      wait(done);
      @(negedge clk);
      for(i=0;i<128;i=i+1)
        if(dmem[i] !== expected_memory[i]) $fatal(1,"Source memory corrupted");
      if(case_id==3)
        for(i=0;i<512;i=i+1)
          if(dmem[i] !== expected_memory[i]) $fatal(1,"Sort memory mismatch address=%h",i*4);
    end
    $fclose(fd);
    $display("ALL TESTS PASSED");
    $finish;
  end
endmodule
