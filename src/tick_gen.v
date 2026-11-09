`timescale 1ns / 1ps
// tick_gen: makes a one-clock-cycle pulse TICK_FREQ times each second.
// Use it for the 1 Hz clock tick and the fast demo tick.
//
// Inputs:  clk, rst (synchronous, active high)
// Outputs: tick  high for one clk cycle, every CLK_FREQ / TICK_FREQ cycles

module tick_gen #(
    parameter CLK_FREQ  = 100_000_000,
    parameter TICK_FREQ = 1
) (
    input  wire clk,
    input  wire rst,
    output reg  tick
);

    localparam DIVISOR = CLK_FREQ / TICK_FREQ;
    localparam CNT_W   = $clog2(DIVISOR);

    reg [CNT_W-1:0] count;

    // TODO:
    //   1. Count from 0 to DIVISOR - 1, then go back to 0.
    //   2. Make tick high for the one cycle when count is DIVISOR - 1.
    always @(posedge clk) begin
        if (rst) begin
            count <= 0;
            tick  <= 1'b0;
        end else begin
            tick <= 1'b0;  // TODO: replace with the counter logic
        end
    end

endmodule
