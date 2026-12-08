`timescale 1ns / 1ps

/*
    By ywy_c_asm
    Alter by zyj
    Simple CPU lab checker

    address space:
        0xXXXX0000: test end register (write only)
        0xXXXX0004: simulation register (read only)
        0xXXXX0008: status register ([0]: if end, [1]: if wa, [2]: if tle) (read only)
        0xXXXX000c: last accepted PC (read only)
        0xXXXX0010: error instruction (read only)
        0xXXXX0014: error pc (read only)
        0xXXXX0018: error waddr (read only)
        0xXXXX001c: error wdata (read only)
        0xXXXX0020: ans instruction (read only)
        0xXXXX0024: ans pc (read only)
        0xXXXX0028: ans waddr (read only)
        0xXXXX002c: ans wdata (read only)
        0xXXXX0030: counter (read only)
*/

`define     ANS_LENGTH      32'd21

`define     ADDR_TESTEND    16'h0000
`define     ADDR_SIM        16'h0004
`define     ADDR_STATUS     16'h0008
`define     ADDR_LASTPC     16'h000c
`define     ADDR_ERRINST    16'h0010
`define     ADDR_ERRPC      16'h0014
`define     ADDR_ERRWADDR   16'h0018
`define     ADDR_ERRWDATA   16'h001c
`define     ADDR_ANSINST    16'h0020
`define     ADDR_ANSPC      16'h0024
`define     ADDR_ANSWADDR   16'h0028
`define     ADDR_ANSWDATA   16'h002c
`define     ADDR_COUNTER    16'h0030

`define     NULL_PC         32'hfffffffc

module cpu_checker
#(parameter SIMULATION=0)
(
    input       clk,
    input       resetn,

    input           checker_rvalid,
    output          checker_rready,
    input[31:0]     checker_raddr,
    output[31:0]    checker_rdata,
    input           checker_wen,
    input[31:0]     checker_waddr,
    input[31:0]     checker_wdata,

    // debug signals
    input [31:0]    debug_wb_pc     ,  // 褰撳墠姝ｅ湪鎵ц鎸囦护鐨凱C
    input           debug_wb_rf_wen ,  // 褰撳墠閫氱敤瀵勫瓨鍣ㄧ粍鐨勫啓浣胯兘淇″彿
    input [4 :0]    debug_wb_rf_addr,  // 褰撳墠閫氱敤瀵勫瓨鍣ㄧ粍鍐欏洖鐨勫瘎瀛樺櫒缂栧彿
    input [31:0]    debug_wb_rf_wdata  // 褰撳墠鎸囦护锟??瑕佸啓鍥炵殑鏁版嵁

    );

    reg[31:0]   testend;
    reg[31:0]   sim;
    reg[31:0]   status;
    reg[31:0]   lastpc;
    reg[31:0]   errinst;
    reg[31:0]   errpc;
    reg[31:0]   errwaddr;
    reg[31:0]   errwdata;
    reg[31:0]   ansinst;
    reg[31:0]   anspc;
    reg[31:0]   answaddr;
    reg[31:0]   answdata;
    reg[31:0]   counter;

    always@(posedge clk) begin
        if(~resetn)
            counter <= 0;
        else
            counter <= counter + 1;
    end

    // tle, err, tle|err|eof
    wire fin = status[2] | status[1] | status[0];

    initial begin
        sim = SIMULATION;
    end

    always@(posedge clk) begin
        if(SIMULATION) begin
            if(testend) begin
                $finish;
            end
        end
    end

    assign checker_rready = checker_rvalid;

    reg[31:0]   rdata;
    assign checker_rdata = rdata;
    always_comb begin
        case(checker_raddr[15:0])
        `ADDR_TESTEND:      rdata = testend;
        `ADDR_SIM:          rdata = sim;
        `ADDR_STATUS:       rdata = status;
        `ADDR_LASTPC:       rdata = lastpc;
        `ADDR_ERRINST:      rdata = errinst;
        `ADDR_ERRPC:        rdata = errpc;
        `ADDR_ERRWADDR:     rdata = errwaddr;
        `ADDR_ERRWDATA:     rdata = errwdata;
        `ADDR_ANSINST:      rdata = ansinst;
        `ADDR_ANSPC:        rdata = anspc;
        `ADDR_ANSWADDR:     rdata = answaddr;
        `ADDR_ANSWDATA:     rdata = answdata;
        `ADDR_COUNTER:      rdata = counter;
        default:            rdata = 0;
        endcase
    end

    always@(posedge clk) begin
        if(~resetn)
            testend<=0;
        else begin
            if(checker_wen & (checker_waddr[15:0] == `ADDR_TESTEND))
                testend<=checker_wdata;
        end
    end

    wire[31:0]      a_pc;
    wire[4:0]       a_waddr;
    wire[31:0]      a_wdata;
    wire[31:0]      a_inst;
    cpu_inst_rom ir_ans(
        .a(a_pc[9:2]),
        .spo(a_inst)
    );

    wire[31:0] debug_inst;
    cpu_inst_rom ir_debug(
        .a(debug_wb_pc[9:2]),
        .spo(debug_inst)
    );

    reg[5:0]        ptr;
    wire[63:0]      ans_out;
    cpu_ans_rom ansr(
        .a(ptr),
        .spo(ans_out)
    );

    assign a_wdata = ans_out[31:0];
    assign a_waddr = ans_out[36:32];
    assign a_pc = {16'b0, ans_out[52:37]};

    wire eof = ptr == (`ANS_LENGTH - 1);
    wire err = (a_pc != debug_wb_pc) |
               (a_waddr != debug_wb_rf_addr) |
               (a_wdata != debug_wb_rf_wdata);
    wire tle = counter > 32'd50000;

    always@(posedge clk) begin
        if (~resetn) begin
            ptr <= 0;
            status <= 0;
            lastpc <= `NULL_PC;
            errinst <= 0;
            errpc <= `NULL_PC;
            errwaddr <= 0;
            errwdata <= 0;
            ansinst <= 0;
            anspc <= `NULL_PC;
            answaddr <= 0;
            answdata <= 0;
        end
        else begin
            if (~fin) begin
                if (SIMULATION) begin
                    if ($isunknown(debug_wb_rf_wen)) begin
                        $display("---------------------------");
                        $display("Simulator: Detect unknown debug_wb_rf_wen=%b at %d ns",
                            debug_wb_rf_wen, $time);
                        $display("Simulator: Simulation stopped. Check your CPU :-(");
                        $display("---------------------------");
                        $finish;
                    end else if (debug_wb_rf_wen && (
                        $isunknown(debug_wb_pc) ||
                        $isunknown(debug_wb_rf_addr) ||
                        $isunknown(debug_wb_rf_wdata)
                    )) begin
                        $display("---------------------------");
                        $display("Simulator: Detect unknown signals at %d ns", $time);
                        $display("Simulator: debug_wb_pc=0x%h, debug_wb_rf_addr=0x%h, debug_wb_rf_wdata=0x%h",
                            debug_wb_pc, debug_wb_rf_addr, debug_wb_rf_wdata);
                        $display("Simulator: Simulation stopped. Check your CPU :-(");
                        $display("---------------------------");
                        $finish;
                    end
                end
                if (tle) begin
                    status <= 32'b101;
                    if (SIMULATION) begin
                        $display("Simulator: Time limit exceeded at %d ns", $time);
                    end
                end else if (debug_wb_rf_wen) begin
                    status <= {30'b0, err, err | eof};
                    lastpc <= anspc;
                    errinst <= debug_inst;
                    errpc <= debug_wb_pc;
                    errwaddr <= debug_wb_rf_addr;
                    errwdata <= debug_wb_rf_wdata;
                    ansinst <= a_inst;
                    anspc <= a_pc;
                    answaddr <= a_waddr;
                    answdata <= a_wdata;
                    ptr <= ptr + 1;

                    if(SIMULATION & err) begin
                        $display("---------------------------");
                        $display("Simulator: Wrong answer at %d ns", $time);
                    end
                end
            end
        end
    end


endmodule
