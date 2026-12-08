`timescale 1ns / 1ps

// 2-bit, 2-to-1 multiplexer.
module mux_2_1 (
    input  wire [1:0] d0,
    input  wire [1:0] d1,
    input  wire       select,
    output wire [1:0] out
);

    assign out = select ? d1 : d0;

endmodule
