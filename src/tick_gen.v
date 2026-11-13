`timescale 1ns / 1ps

// Tick generator.
// tick is high for one clock, TICK_FREQ times each second.
// top uses one at 1 Hz (the clock) and one at 60 Hz (demo mode).
// DIVISOR = CLK_FREQ / TICK_FREQ, so 100 MHz / 1 Hz = 100,000,000 clocks per tick.
module tick_gen #(
    parameter CLK_FREQ  = 100_000_000,   // board clock in Hz
    parameter TICK_FREQ = 1              // ticks per second
    )(
    input      clk,
    input      rst,    // active-high, synchronous
    output reg tick    // high for one clock
    );

    localparam DIVISOR = CLK_FREQ / TICK_FREQ;
    localparam CNT_W   = $clog2(DIVISOR);   // counter width

    // Starting values at power-up
    reg [CNT_W-1:0] count = 0;
    initial tick = 1'b0;

    // Count from 0 to DIVISOR - 1, then pulse tick and start over
    always @(posedge clk) begin
        if (rst) begin
            count <= 0;
            tick  <= 1'b0;
        end
        else if (count == DIVISOR - 1) begin
            count <= 0;
            tick  <= 1'b1;
        end
        else begin
            count <= count + 1'b1;
            tick  <= 1'b0;
        end
    end

endmodule
