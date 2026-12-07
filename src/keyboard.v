`timescale 1ns / 1ps

// USB keyboard on the USB HOST port: keys 1, 2, 3 pick the chart, and the
// left / right arrows step through the chart's time ranges. Every key press
// also goes to order_entry (key_press), which takes typed orders. While one
// is being typed (typing = 1), 1, 2, 3 are digits and don't pick the chart.
// The board turns the keyboard into PS/2: the keyboard drives ps2_clk and
// puts one bit on ps2_data at each falling edge of ps2_clk. One key code
// is 11 bits: start (0), 8 data bits (lowest bit first), odd parity, stop (1).
//
//   key 1 sends 16    ->  sel_index = 0 (SPY)
//   key 2 sends 1E    ->  sel_index = 1 (QQQ)
//   key 3 sends 26    ->  sel_index = 2 (DIA)
//   left  sends E0 6B ->  one pulse on range_prev
//   right sends E0 74 ->  one pulse on range_next
//
// The arrows also count without the E0 (6B or 74 alone). The board's USB
// chip may leave the E0 out, and keypad 4 / 6 (number lock off) are the
// same keys anyway. last_code shows the last code on the LEDs, to check
// what the board sends.
//
// Letting go of a key sends F0 and the code again (E0 F0 6B for an arrow).
// The F0 is remembered, so a release does nothing.
// A code only counts if its start, parity, and stop bits are right. If the
// keyboard goes quiet in the middle of a code for 1 ms (for example it was
// unplugged), the half code is thrown away, so the next key still works.
module keyboard #(
    parameter CLK_FREQ = 100_000_000    // board clock in Hz
    )(
    input            clk,
    input            rst,          // active-high, synchronous
    input            ps2_clk,      // from the keyboard (pin F4)
    input            ps2_data,     // from the keyboard (pin B2)
    input            typing,       // 1 = keys 1 2 3 are part of an order
    output reg [1:0] sel_index,    // 0 SPY, 1 QQQ, 2 DIA
    output reg       range_prev,   // one clock pulse: left arrow pressed
    output reg       range_next,   // one clock pulse: right arrow pressed
    output reg       key_press,    // one clock pulse: a key was pressed, last_code says which
    output reg [7:0] last_code     // the last good code (E0 and F0 included)
    );

    localparam TIMEOUT = CLK_FREQ / 1000;   // 1 ms in clocks
    localparam TW      = $clog2(TIMEOUT + 1);

    // Starting values at power-up
    reg [2:0]    clk_sync  = 3'b111;   // ps2_clk through flip-flops (idle high)
    reg [1:0]    data_sync = 2'b11;    // ps2_data through flip-flops
    reg [9:0]    frame     = 0;        // the first 10 bits of a code
    reg [3:0]    count     = 0;        // how many bits so far (0-10)
    reg [TW-1:0] quiet     = 0;        // clocks since the last bit
    reg          ext       = 0;        // the last code was E0 (an arrow is coming)
    reg          release_  = 0;        // the last code was F0 (a key was let go)
    initial sel_index  = 0;
    initial range_prev = 0;
    initial range_next = 0;
    initial key_press  = 0;
    initial last_code  = 0;

    // Falling edge of the keyboard clock: was 1, now 0
    wire fall = clk_sync[2] & ~clk_sync[1];

    // The whole code once the 11th bit (stop) comes in
    wire [10:0] full = {data_sync[1], frame};
    wire [7:0]  code = full[8:1];
    wire        good = (full[0] == 0) && (full[10] == 1) && (^full[9:1] == 1);

    always @(posedge clk) begin
        clk_sync   <= {clk_sync[1:0], ps2_clk};
        data_sync  <= {data_sync[0], ps2_data};
        range_prev <= 0;
        range_next <= 0;
        key_press  <= 0;

        if (rst) begin
            count     <= 0;
            quiet     <= 0;
            ext       <= 0;
            release_  <= 0;
            sel_index <= 0;
            last_code <= 0;
        end
        else if (fall) begin
            quiet <= 0;
            if (count < 10) begin
                frame <= {data_sync[1], frame[9:1]};   // lowest bit comes first
                count <= count + 1;
            end
            else begin                                 // 11th bit: the code is done
                count <= 0;
                if (good) begin
                    last_code <= code;
                    if (code == 8'hE0)
                        ext <= 1;
                    else if (code == 8'hF0)
                        release_ <= 1;
                    else begin
                        // A key code: act on presses only, then forget the prefixes
                        if (!release_) begin
                            if (!ext && !typing && code == 8'h16) sel_index <= 0;
                            if (!ext && !typing && code == 8'h1E) sel_index <= 1;
                            if (!ext && !typing && code == 8'h26) sel_index <= 2;
                            if (code == 8'h6B) range_prev <= 1;   // with or without E0
                            if (code == 8'h74) range_next <= 1;
                            // Of the E0 keys, only keypad Enter is used to type
                            if (!ext || code == 8'h5A) key_press <= 1;
                        end
                        ext      <= 0;
                        release_ <= 0;
                    end
                end
            end
        end
        else if (count != 0) begin
            // In the middle of a code: give up after 1 ms of quiet
            if (quiet == TIMEOUT)
                count <= 0;
            else
                quiet <= quiet + 1;
        end
    end

endmodule
