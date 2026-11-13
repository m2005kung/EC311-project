`timescale 1ns / 1ps

// USB keyboard on the USB HOST port: keys 1, 2, 3 pick the chart.
// The board turns the keyboard into PS/2: the keyboard drives ps2_clk and
// puts one bit on ps2_data at each falling edge of ps2_clk. One key code
// is 11 bits: start (0), 8 data bits (lowest bit first), odd parity, stop (1).
//
//   key 1 sends 16    ->  sel_index = 0 (SPY)
//   key 2 sends 1E    ->  sel_index = 1 (QQQ)
//   key 3 sends 26    ->  sel_index = 2 (DIA)
//
// Letting go of a key sends F0 and the code again, which just picks the
// same index again, so releases need no special case.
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
    output reg [1:0] sel_index     // 0 SPY, 1 QQQ, 2 DIA
    );

    localparam TIMEOUT = CLK_FREQ / 1000;   // 1 ms in clocks
    localparam TW      = $clog2(TIMEOUT + 1);

    // Starting values at power-up
    reg [2:0]    clk_sync  = 3'b111;   // ps2_clk through flip-flops (idle high)
    reg [1:0]    data_sync = 2'b11;    // ps2_data through flip-flops
    reg [9:0]    frame     = 0;        // the first 10 bits of a code
    reg [3:0]    count     = 0;        // how many bits so far (0-10)
    reg [TW-1:0] quiet     = 0;        // clocks since the last bit
    initial sel_index = 0;

    // Falling edge of the keyboard clock: was 1, now 0
    wire fall = clk_sync[2] & ~clk_sync[1];

    // The whole code once the 11th bit (stop) comes in
    wire [10:0] full = {data_sync[1], frame};
    wire [7:0]  code = full[8:1];
    wire        good = (full[0] == 0) && (full[10] == 1) && (^full[9:1] == 1);

    always @(posedge clk) begin
        clk_sync  <= {clk_sync[1:0], ps2_clk};
        data_sync <= {data_sync[0], ps2_data};

        if (rst) begin
            count     <= 0;
            quiet     <= 0;
            sel_index <= 0;
        end
        else if (fall) begin
            quiet <= 0;
            if (count < 10) begin
                frame <= {data_sync[1], frame[9:1]};   // lowest bit comes first
                count <= count + 1;
            end
            else begin                                 // 11th bit: the code is done
                count <= 0;
                if (good && code == 8'h16) sel_index <= 0;
                if (good && code == 8'h1E) sel_index <= 1;
                if (good && code == 8'h26) sel_index <= 2;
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
