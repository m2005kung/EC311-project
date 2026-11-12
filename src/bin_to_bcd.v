`timescale 1ns / 1ps
// bin_to_bcd: converts an unsigned binary number to BCD digits.
// Combinational logic only (double dabble / shift-and-add-3).
// Used by seven_seg (clock digits) and screen_layout (prices, cash, P/L).
//
// Parameters: BIN_W   width of the binary input
//             DIGITS  number of BCD digits out (must hold 2^BIN_W - 1)
// Inputs:  bin
// Outputs: bcd   4 bits for each digit; bcd[3:0] is the ones digit

module bin_to_bcd #(
    parameter BIN_W  = 32,
    parameter DIGITS = 10
) (
    input  wire [BIN_W-1:0]    bin,
    output wire [4*DIGITS-1:0] bcd
);

    // Double dabble:
    //   Start with bcd = 0. For each input bit, from the MSB to the LSB:
    //     1. Add 3 to each BCD digit that is 5 or more.
    //     2. Shift bcd left by one and put the input bit in bcd[0].
    // A function plus assign (not always @*), so the output is right from
    // time 0 in simulation too.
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
