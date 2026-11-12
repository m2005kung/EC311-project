`timescale 1ns / 1ps

// Button debouncer for one push button.
// The button must be steady for DEBOUNCE_MS before btn_level changes.
// btn_pulse is high for one clock each time the button is pressed.
module debounce #(
    parameter CLK_FREQ    = 100_000_000,
    parameter DEBOUNCE_MS = 10
    )(
    input      clk,
    input      rst,
    input      btn_in,      // raw button pin, not synced
    output reg btn_level,   // clean level, high while held
    output reg btn_pulse    // one clock when pressed
    );

    localparam STABLE_CYCLES = (CLK_FREQ / 1000) * DEBOUNCE_MS;
    localparam CNT_W         = $clog2(STABLE_CYCLES + 1);   // counter width

    // Starting values at power-up
    reg [1:0]       sync = 2'b00;   // two flip-flops to sync btn_in
    reg [CNT_W-1:0] count = 0;
    initial btn_level = 1'b0;
    initial btn_pulse = 1'b0;

    // TODO:
    //   1. Pass btn_in through the two flip-flops in sync.
    //   2. If sync[1] is not equal to btn_level, count up. Else clear count.
    //   3. When count gets to STABLE_CYCLES, set btn_level to sync[1].
    //   4. Make btn_pulse high for one clock when btn_level goes 0 -> 1.
    always @(posedge clk) begin
        if (rst) begin
            sync      <= 2'b00;
            count     <= 0;
            btn_level <= 1'b0;
            btn_pulse <= 1'b0;
        end
        else begin
            sync      <= {sync[0], btn_in};
            btn_pulse <= 1'b0;   // TODO
        end
    end

endmodule
