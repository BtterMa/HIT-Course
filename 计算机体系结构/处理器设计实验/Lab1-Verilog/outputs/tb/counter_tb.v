`timescale 1ns / 1ps

module counter_tb;

    reg        clk = 1'b0;
    reg        rst = 1'b1;
    wire [3:0] T;

    reg  [3:0] expected;
    integer    errors;
    integer    cycle;

    counter dut (
        .clk(clk),
        .rst(rst),
        .T(T)
    );

    always #5 clk = ~clk;

    initial begin
        $dumpfile("counter_tb.vcd");
        $dumpvars(0, counter_tb);

        errors = 0;

        @(posedge clk);
        #1;
        if (T !== 4'b1000) begin
            $display("FAIL reset: T=%04b expected=1000", T);
            errors = errors + 1;
        end

        @(negedge clk);
        rst = 1'b0;

        expected = 4'b0100;
        for (cycle = 0; cycle < 4; cycle = cycle + 1) begin
            @(posedge clk);
            #1;
            if (T !== expected) begin
                $display("FAIL cycle %0d: T=%04b expected=%04b", cycle, T, expected);
                errors = errors + 1;
            end
            expected = {expected[0], expected[3:1]};
        end

        @(negedge clk);
        rst = 1'b1;
        @(posedge clk);
        #1;
        if (T !== 4'b1000) begin
            $display("FAIL re-reset: T=%04b expected=1000", T);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("Counter test PASS, one-hot sequence and reset verified.");
        else
            $display("Counter test FAIL, errors=%0d", errors);

        $finish;
    end

endmodule
