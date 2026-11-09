`timescale 1ns / 1ps
// debounce: cleans one push-button input.
// The button must be stable for DEBOUNCE_MS before the output changes.
//
// Inputs:  clk, rst, btn_in (raw button pin, not synchronized)
// Outputs: btn_level  the clean button level (high while held)
//          btn_pulse  high for one clk cycle when the button is pressed

module debounce #(
    parameter CLK_FREQ    = 100_000_000,
    parameter DEBOUNCE_MS = 10
) (
    input  wire clk,
    input  wire rst,
    input  wire btn_in,
    output reg  btn_level,
    output reg  btn_pulse
);

    localparam STABLE_CYCLES = (CLK_FREQ / 1000) * DEBOUNCE_MS;
    localparam CNT_W         = $clog2(STABLE_CYCLES + 1);

    reg [1:0]       sync;   // two-flop synchronizer for btn_in
    reg [CNT_W-1:0] count;

    // TODO:
    //   1. Pass btn_in through the two flip-flops in sync.
    //   2. If sync[1] is not equal to btn_level, count up. Else clear count.
    //   3. When count reaches STABLE_CYCLES, set btn_level to sync[1].
    //   4. Make btn_pulse high for one cycle when btn_level goes 0 -> 1.
    always @(posedge clk) begin
        if (rst) begin
            sync      <= 2'b00;
            count     <= 0;
            btn_level <= 1'b0;
            btn_pulse <= 1'b0;
        end else begin
            sync      <= {sync[0], btn_in};
            btn_pulse <= 1'b0;  // TODO
        end
    end

endmodule
