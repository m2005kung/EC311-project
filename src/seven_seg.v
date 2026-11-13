`timescale 1ns / 1ps

// Drives the 8-digit 7-segment display (Nexys A7, common anode).
// Only one digit is on at a time. It moves to the next digit about
// 1000 times a second, so all 8 digits look on.
module seven_seg #(
    parameter CLK_FREQ     = 100_000_000,
    parameter REFRESH_FREQ = 1000          // digit changes each second (all 8 digits)
    )(
    input             clk,
    input             rst,
    input      [31:0] digits,       // 8 BCD digits, digits[3:0] is the rightmost (digit 0)
    input      [7:0]  dp_mask,      // bit i = 1 turns on the decimal point of digit i
    input      [7:0]  blank_mask,   // bit i = 1 turns digit i off
    output reg [6:0]  seg,          // active-low, order is g f e d c b a
    output reg        dp,           // active-low
    output reg [7:0]  an            // active-low, an[0] is the rightmost digit
    );

    localparam DIVISOR = CLK_FREQ / REFRESH_FREQ;
    localparam CNT_W   = $clog2(DIVISOR);

    // Starting values at power-up
    reg [CNT_W-1:0] refresh_count = 0;
    reg [2:0]       digit_sel = 3'd0;   // digit on the display now

    wire [3:0] cur_digit = digits[4*digit_sel +: 4];

    // Move to the next digit every DIVISOR clocks
    always @(posedge clk) begin
        if (rst) begin
            refresh_count <= 0;
            digit_sel     <= 3'd0;
        end
        else if (refresh_count == DIVISOR - 1) begin
            refresh_count <= 0;
            digit_sel     <= digit_sel + 1'b1;   // 7 goes back to 0 by itself
        end
        else
            refresh_count <= refresh_count + 1'b1;
    end

    // Turn on one digit and its decimal point, then number to 7-seg pattern
    always @(*) begin
        an            = 8'hFF;
        an[digit_sel] = blank_mask[digit_sel];   // 0 = this digit on
        dp            = ~dp_mask[digit_sel];
        case (cur_digit)
            4'd0:    seg = 7'b1000000;
            4'd1:    seg = 7'b1111001;
            4'd2:    seg = 7'b0100100;
            4'd3:    seg = 7'b0110000;
            4'd4:    seg = 7'b0011001;
            4'd5:    seg = 7'b0010010;
            4'd6:    seg = 7'b0000010;
            4'd7:    seg = 7'b1111000;
            4'd8:    seg = 7'b0000000;
            4'd9:    seg = 7'b0010000;
            default: seg = 7'b1111111;
        endcase
    end

endmodule
