`timescale 1ns / 1ps

module tb_inst_decoder;

    reg  [31:0] inst;
    wire [ 4:0] rf_raddr1;
    wire [ 4:0] rf_raddr2;
    wire        rf_we;
    wire [ 4:0] rf_waddr;
    wire        use_imm;
    wire [11:0] alu_op;
    wire        mem_en;
    wire [ 3:0] mem_we;
    wire        res_from_mem;
    wire        br_taken;
    wire        invalid;

    integer errors;

    inst_decoder dut (
        .inst(inst),
        .rf_raddr1(rf_raddr1),
        .rf_raddr2(rf_raddr2),
        .rf_we(rf_we),
        .rf_waddr(rf_waddr),
        .use_imm(use_imm),
        .alu_op(alu_op),
        .mem_en(mem_en),
        .mem_we(mem_we),
        .res_from_mem(res_from_mem),
        .br_taken(br_taken),
        .invalid(invalid)
    );

    task check;
        input [31:0] test_inst;
        input [ 4:0] exp_raddr1;
        input [ 4:0] exp_raddr2;
        input        exp_rf_we;
        input [ 4:0] exp_waddr;
        input        exp_use_imm;
        input [11:0] exp_alu_op;
        input        exp_mem_en;
        input [ 3:0] exp_mem_we;
        input        exp_res_from_mem;
        input        exp_br_taken;
        input        exp_invalid;
        begin
            inst = test_inst;
            #10;
            if ({rf_raddr1, rf_raddr2, rf_we, rf_waddr, use_imm, alu_op,
                 mem_en, mem_we, res_from_mem, br_taken, invalid} !==
                {exp_raddr1, exp_raddr2, exp_rf_we, exp_waddr, exp_use_imm,
                 exp_alu_op, exp_mem_en, exp_mem_we, exp_res_from_mem,
                 exp_br_taken, exp_invalid}) begin
                errors = errors + 1;
                $display("ERROR inst=%08h got r1=%0d r2=%0d rf_we=%b wa=%0d imm=%b alu=%03h mem_en=%b mem_we=%h res_mem=%b br=%b inv=%b",
                         inst, rf_raddr1, rf_raddr2, rf_we, rf_waddr, use_imm,
                         alu_op, mem_en, mem_we, res_from_mem, br_taken, invalid);
            end
            else begin
                $display("PASS  inst=%08h", inst);
            end
        end
    endtask

    initial begin
        errors = 0;
        inst = 32'b0;

        // Official test sequence.
        check(32'h00100823, 5'd1,  5'd2,  1'b1, 5'd3,  1'b0, 12'h001, 1'b0, 4'h0, 1'b0, 1'b0, 1'b0); // add.w
        check(32'h00111486, 5'd4,  5'd5,  1'b1, 5'd6,  1'b0, 12'h002, 1'b0, 4'h0, 1'b0, 1'b0, 1'b0); // sub.w
        check(32'h0015a0e9, 5'd7,  5'd8,  1'b1, 5'd9,  1'b0, 12'h080, 1'b0, 4'h0, 1'b0, 1'b0, 1'b0); // xor
        check(32'h001c1021, 5'd0,  5'd0,  1'b0, 5'd0,  1'b0, 12'h000, 1'b0, 4'h0, 1'b0, 1'b0, 1'b1); // mul.w: invalid here
        check(32'h00408d4b, 5'd10, 5'd0,  1'b1, 5'd11, 1'b1, 12'h100, 1'b0, 4'h0, 1'b0, 1'b0, 1'b0); // slli.w
        check(32'h029e018d, 5'd12, 5'd0,  1'b1, 5'd13, 1'b1, 12'h001, 1'b0, 4'h0, 1'b0, 1'b0, 1'b0); // addi.w
        check(32'h288011cf, 5'd14, 5'd0,  1'b1, 5'd15, 1'b1, 12'h001, 1'b1, 4'h0, 1'b1, 1'b0, 1'b0); // ld.w
        check(32'h5c0010a1, 5'd0,  5'd0,  1'b0, 5'd0,  1'b0, 12'h000, 1'b0, 4'h0, 1'b0, 1'b0, 1'b1); // bne: invalid here
        check(32'h29bff211, 5'd16, 5'd17, 1'b0, 5'd0,  1'b1, 12'h001, 1'b1, 4'hf, 1'b0, 1'b0, 1'b0); // st.w
        check(32'h53ffffff, 5'd31, 5'd0,  1'b0, 5'd0,  1'b0, 12'h000, 1'b0, 4'h0, 1'b0, 1'b1, 1'b0); // b
        check(32'h02bfcd05, 5'd8,  5'd0,  1'b1, 5'd5,  1'b1, 12'h001, 1'b0, 4'h0, 1'b0, 1'b0, 1'b0); // addi.w negative imm
        check(32'h28802253, 5'd18, 5'd0,  1'b1, 5'd19, 1'b1, 12'h001, 1'b1, 4'h0, 1'b1, 1'b0, 1'b0); // ld.w
        check(32'h29802245, 5'd18, 5'd5,  1'b0, 5'd0,  1'b1, 12'h001, 1'b1, 4'hf, 1'b0, 1'b0, 1'b0); // st.w
        check(32'h00408a95, 5'd20, 5'd0,  1'b1, 5'd21, 1'b1, 12'h100, 1'b0, 4'h0, 1'b0, 1'b0, 1'b0); // slli.w
        check(32'hffffffff, 5'd0,  5'd0,  1'b0, 5'd0,  1'b0, 12'h000, 1'b0, 4'h0, 1'b0, 1'b0, 1'b1); // arbitrary invalid

        if (errors == 0)
            $display("ALL DECODER TESTS PASSED");
        else
            $display("DECODER TEST FAILED: %0d error(s)", errors);

        $finish;
    end

endmodule
