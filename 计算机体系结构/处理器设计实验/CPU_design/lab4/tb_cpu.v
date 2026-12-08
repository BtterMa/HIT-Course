`timescale 1ns / 1ps

module tb_cpu;
    reg clk;
    reg resetn;
    wire inst_sram_en;
    wire [31:0] inst_sram_addr;
    wire [31:0] inst_sram_rdata;
    wire data_sram_en;
    wire [3:0] data_sram_wen;
    wire [31:0] data_sram_addr;
    wire [31:0] data_sram_wdata;
    wire [31:0] data_sram_rdata;
    wire [31:0] debug_wb_pc;
    wire debug_wb_rf_wen;
    wire [4:0] debug_wb_rf_wnum;
    wire [31:0] debug_wb_rf_wdata;

    reg [31:0] inst_mem [0:255];
    reg [31:0] data_mem [0:255];
    reg [31:0] exp_pc [0:21];
    reg [4:0] exp_wnum [0:21];
    reg [31:0] exp_wdata [0:21];
    integer i;
    integer ptr;
    integer errors;
    integer cycles;

    cpu dut(
        .clk(clk), .resetn(resetn),
        .inst_sram_en(inst_sram_en), .inst_sram_addr(inst_sram_addr),
        .inst_sram_rdata(inst_sram_rdata),
        .data_sram_en(data_sram_en), .data_sram_wen(data_sram_wen),
        .data_sram_addr(data_sram_addr), .data_sram_wdata(data_sram_wdata),
        .data_sram_rdata(data_sram_rdata),
        .debug_wb_pc(debug_wb_pc), .debug_wb_rf_wen(debug_wb_rf_wen),
        .debug_wb_rf_wnum(debug_wb_rf_wnum),
        .debug_wb_rf_wdata(debug_wb_rf_wdata)
    );

    assign inst_sram_rdata = inst_sram_en ? inst_mem[inst_sram_addr[9:2]] : 32'hz;
    assign data_sram_rdata = (data_sram_en && (data_sram_wen == 4'b0))
                           ? data_mem[data_sram_addr[9:2]] : 32'hz;

    always @(posedge clk) begin
        if (data_sram_en) begin
            if (data_sram_wen[0]) data_mem[data_sram_addr[9:2]][7:0]   <= data_sram_wdata[7:0];
            if (data_sram_wen[1]) data_mem[data_sram_addr[9:2]][15:8]  <= data_sram_wdata[15:8];
            if (data_sram_wen[2]) data_mem[data_sram_addr[9:2]][23:16] <= data_sram_wdata[23:16];
            if (data_sram_wen[3]) data_mem[data_sram_addr[9:2]][31:24] <= data_sram_wdata[31:24];
        end
    end

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (!resetn) begin
            ptr <= 0;
            cycles <= 0;
        end
        else begin
            cycles <= cycles + 1;
            if (debug_wb_rf_wen) begin
                if ({debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata} !==
                    {exp_pc[ptr], exp_wnum[ptr], exp_wdata[ptr]}) begin
                    errors = errors + 1;
                    $display("ERROR #%0d got pc=%08h r%0d=%08h expected pc=%08h r%0d=%08h",
                             ptr, debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata,
                             exp_pc[ptr], exp_wnum[ptr], exp_wdata[ptr]);
                end
                else
                    $display("PASS #%0d pc=%08h r%0d=%08h",
                             ptr, debug_wb_pc, debug_wb_rf_wnum, debug_wb_rf_wdata);

                if (ptr == 21) begin
                    if (errors == 0) $display("ALL CPU TESTS PASSED");
                    else $display("CPU TEST FAILED: %0d error(s)", errors);
                    $finish;
                end
                ptr <= ptr + 1;
            end
            if (cycles > 200) begin
                $display("CPU TEST TIMEOUT: ptr=%0d errors=%0d", ptr, errors);
                $finish;
            end
        end
    end

    initial begin
        clk = 0;
        resetn = 0;
        ptr = 0;
        errors = 0;
        cycles = 0;
        for (i=0; i<256; i=i+1) begin
            inst_mem[i] = 32'h50000000;
            data_mem[i] = 0;
        end

        inst_mem[ 0]=32'h02801400; inst_mem[ 1]=32'h029fa401;
        inst_mem[ 2]=32'h02a20022; inst_mem[ 3]=32'h03845003;
        inst_mem[ 4]=32'h0040b064; inst_mem[ 5]=32'h03945085;
        inst_mem[ 6]=32'h02be5c06; inst_mem[ 7]=32'h00101847;
        inst_mem[ 8]=32'h00111868; inst_mem[ 9]=32'h00111c88;
        inst_mem[10]=32'h00111428; inst_mem[11]=32'h0015a0e0;
        inst_mem[12]=32'h0015a0a9; inst_mem[13]=32'h001c092a;
        inst_mem[14]=32'h0220014b; inst_mem[15]=32'h0213480c;
        inst_mem[16]=32'h29800005; inst_mem[17]=32'h29801001;
        inst_mem[18]=32'h28be5c4d; inst_mem[19]=32'h28bbc06e;
        inst_mem[20]=32'h5c0008ad; inst_mem[21]=32'h03800001;
        inst_mem[22]=32'h5c000800; inst_mem[23]=32'h00158021;
        inst_mem[24]=32'h5c0009a0; inst_mem[25]=32'h00100001;
        inst_mem[26]=32'h50000c00; inst_mem[27]=32'h02b00443;
        inst_mem[28]=32'h50000c00; inst_mem[29]=32'h03901022;
        inst_mem[30]=32'h53fff7ff; inst_mem[31]=32'h001c0c64;
        inst_mem[32]=32'h001c0cc5; inst_mem[33]=32'h50000000;
        inst_mem[34]=32'h00100000;

        exp_pc[ 0]=32'h04; exp_wnum[ 0]= 1; exp_wdata[ 0]=32'h000007e9;
        exp_pc[ 1]=32'h08; exp_wnum[ 1]= 2; exp_wdata[ 1]=32'h00000069;
        exp_pc[ 2]=32'h0c; exp_wnum[ 2]= 3; exp_wdata[ 2]=32'h00000114;
        exp_pc[ 3]=32'h10; exp_wnum[ 3]= 4; exp_wdata[ 3]=32'h00114000;
        exp_pc[ 4]=32'h14; exp_wnum[ 4]= 5; exp_wdata[ 4]=32'h00114514;
        exp_pc[ 5]=32'h18; exp_wnum[ 5]= 6; exp_wdata[ 5]=32'hffffff97;
        exp_pc[ 6]=32'h1c; exp_wnum[ 6]= 7; exp_wdata[ 6]=32'h00000000;
        exp_pc[ 7]=32'h20; exp_wnum[ 7]= 8; exp_wdata[ 7]=32'h0000017d;
        exp_pc[ 8]=32'h24; exp_wnum[ 8]= 8; exp_wdata[ 8]=32'h00114000;
        exp_pc[ 9]=32'h28; exp_wnum[ 9]= 8; exp_wdata[ 9]=32'hffeec2d5;
        exp_pc[10]=32'h30; exp_wnum[10]= 9; exp_wdata[10]=32'hffff87c1;
        exp_pc[11]=32'h34; exp_wnum[11]=10; exp_wdata[11]=32'hffceae29;
        exp_pc[12]=32'h38; exp_wnum[12]=11; exp_wdata[12]=32'h00000001;
        exp_pc[13]=32'h3c; exp_wnum[13]=12; exp_wdata[13]=32'h00000001;
        exp_pc[14]=32'h48; exp_wnum[14]=13; exp_wdata[14]=32'h00114514;
        exp_pc[15]=32'h4c; exp_wnum[15]=14; exp_wdata[15]=32'h000007e9;
        exp_pc[16]=32'h54; exp_wnum[16]= 1; exp_wdata[16]=32'h00000000;
        exp_pc[17]=32'h5c; exp_wnum[17]= 1; exp_wdata[17]=32'h00000000;
        exp_pc[18]=32'h74; exp_wnum[18]= 2; exp_wdata[18]=32'h00000404;
        exp_pc[19]=32'h6c; exp_wnum[19]= 3; exp_wdata[19]=32'h00000005;
        exp_pc[20]=32'h7c; exp_wnum[20]= 4; exp_wdata[20]=32'h00000019;
        exp_pc[21]=32'h80; exp_wnum[21]= 5; exp_wdata[21]=32'hfffffdf3;

        repeat (4) @(posedge clk);
        @(negedge clk);
        resetn = 1;
    end
endmodule
