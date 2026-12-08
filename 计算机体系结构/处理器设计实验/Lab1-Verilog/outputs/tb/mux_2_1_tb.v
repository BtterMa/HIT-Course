`timescale 1ns / 1ps

module mux_2_1_tb;

    reg  [1:0] d0;
    reg  [1:0] d1;
    reg        select;
    wire [1:0] out;

    reg  [5:0] pattern;
    integer    errors;

    mux_2_1 dut (
        .d0(d0),
        .d1(d1),
        .select(select),
        .out(out)
    );

    initial begin
        $dumpfile("mux_2_1_tb.vcd");
        $dumpvars(0, mux_2_1_tb);

        errors = 0;

        // Exhaustive check: 2 data bits x 2 data bits x 1 select bit = 32 cases.
        for (pattern = 0; pattern < 32; pattern = pattern + 1) begin
            d0     = pattern[1:0];
            d1     = pattern[3:2];
            select = pattern[4];
            #10;

            if (out !== (select ? d1 : d0)) begin
                $display("FAIL d0=%02b d1=%02b select=%b out=%02b expected=%02b",
                         d0, d1, select, out, select ? d1 : d0);
                errors = errors + 1;
            end
        end

        if (errors == 0)
            $display("MUX test PASS, 32/32 cases passed.");
        else
            $display("MUX test FAIL, errors=%0d", errors);

        $finish;
    end

endmodule
