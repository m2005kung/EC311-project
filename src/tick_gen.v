`timescale 1ns / 1ps

// Tick generator: a one-clock-cycle pulse TICK_FREQ times each second.
// top uses one at 1 Hz (the clock) and one at 60 Hz (demo mode).
// DIVISOR = CLK_FREQ / TICK_FREQ  -> 100 MHz / 1 Hz = 100,000,000 cycles per tick
module tick_gen #(
    parameter CLK_FREQ  = 100_000_000,   // board clock in Hz
    parameter TICK_FREQ = 1              // ticks per second
    )(
    input      clk,
    input      rst,                      // synchronous, active high
    output reg tick                      // high for one clk cycle
    );

    localparam DIVISOR = CLK_FREQ / TICK_FREQ;
    localparam CNT_W   = $clog2(DIVISOR);

    // ---------- Divider counter: 0 to DIVISOR - 1 ----------
    reg [CNT_W-1:0] count;

    always @(posedge clk) begin
        if (rst) begin
            count <= 0;
            tick  <= 1'b0;
        end else if (count == DIVISOR - 1) begin
            count <= 0;
            tick  <= 1'b1;
        end else begin
            count <= count + 1'b1;
            tick  <= 1'b0;
        end
    end

endmodule
