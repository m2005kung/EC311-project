`timescale 1ns / 1ps

// Binary to BCD converter (double dabble, also called shift-and-add-3).
// Combinational logic only.
// Used by seven_seg (clock digits) and screen_layout (prices, cash, P/L).
module bin_to_bcd #(
    parameter BIN_W  = 32,   // width of the binary input
    parameter DIGITS = 10    // number of BCD digits out (must hold 2^BIN_W - 1)
    )(
    input  [BIN_W-1:0]    bin,
    output [4*DIGITS-1:0] bcd   // 4 bits for each digit, bcd[3:0] is the ones digit
    );

    // Double dabble. Start with 0. For each input bit, from the MSB to the LSB:
    //   1. Add 3 to each BCD digit that is 5 or more.
    //   2. Shift left by one and put the input bit in bit 0.
    // This is a function plus assign (not always @*), so the output is right
    // from time 0 in simulation too.
    function [4*DIGITS-1:0] dabble(input [BIN_W-1:0] b);
        integer i, j;
        begin
            dabble = 0;
            for (i = BIN_W - 1; i >= 0; i = i - 1) begin
                for (j = 0; j < DIGITS; j = j + 1)              // step 1
                    if (dabble[4*j +: 4] >= 4'd5)
                        dabble[4*j +: 4] = dabble[4*j +: 4] + 4'd3;
                dabble = {dabble[4*DIGITS-2:0], b[i]};          // step 2
            end
        end
    endfunction

    assign bcd = dabble(bin);

endmodule
