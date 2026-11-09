`timescale 1ns / 1ps
// seven_seg: drives the 8-digit 7-segment display (Nexys A7, common anode).
// Shows one digit at a time and moves to the next digit about 1000 times
// each second, so all 8 digits look on.
//
// Inputs:  digits      8 BCD digits; digits[3:0] is the rightmost digit (digit 0)
//          dp_mask     bit i = 1 turns on the decimal point of digit i
//          blank_mask  bit i = 1 turns digit i off
// Outputs: seg[6:0]    segments {g, f, e, d, c, b, a}, active low
//          dp          decimal point, active low
//          an[7:0]     digit enables, active low; an[0] is the rightmost digit

module seven_seg #(
    parameter CLK_FREQ     = 100_000_000,
    parameter REFRESH_FREQ = 1000         // digit changes each second (all 8 digits)
) (
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] digits,
    input  wire [7:0]  dp_mask,
    input  wire [7:0]  blank_mask,
    output reg  [6:0]  seg,
    output reg         dp,
    output reg  [7:0]  an
);

    localparam DIVISOR = CLK_FREQ / REFRESH_FREQ;
    localparam CNT_W   = $clog2(DIVISOR);

    reg [CNT_W-1:0] refresh_count;
    reg [2:0]       digit_sel;     // digit on the display now

    wire [3:0] cur_digit = digits[4*digit_sel +: 4];

    // TODO: count refresh_count up to DIVISOR - 1, then add one to digit_sel.
    always @(posedge clk) begin
        if (rst) begin
            refresh_count <= 0;
            digit_sel     <= 3'd0;
        end else begin
            // TODO
        end
    end

    // TODO:
    //   1. an: only bit digit_sel is low, and all bits are high if blank_mask[digit_sel] is 1.
    //   2. seg: the pattern for cur_digit (0-9). Remember: active low.
    //   3. dp: low when dp_mask[digit_sel] is 1.
    always @* begin
        an  = 8'hFF;
        seg = 7'h7F;
        dp  = 1'b1;
        case (cur_digit)
            // TODO: one case for each digit 0-9
            default: seg = 7'h7F;
        endcase
    end

endmodule
