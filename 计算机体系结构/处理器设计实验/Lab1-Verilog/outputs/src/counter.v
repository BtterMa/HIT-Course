`timescale 1ns / 1ps

// 4-bit beat generator based on a one-hot ring shift register.
// State sequence: 1000 -> 0100 -> 0010 -> 0001 -> 1000 -> ...
module counter (
    input  wire       clk,
    input  wire       rst,
    output reg  [3:0] T
);

    always @(posedge clk) begin
        if (rst)
            T <= 4'b1000;
        else
            T <= {T[0], T[3:1]};
    end

endmodule
