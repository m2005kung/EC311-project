`timescale 1ns / 1ps

// Integer square root, one bit each clock (32 clocks).
// root = floor(sqrt(value)). chart_history uses it for the standard
// deviation of the Bollinger bands.
module isqrt(
    input             clk,
    input             rst,
    input             start,    // one clock pulse, with value
    input      [63:0] value,
    output reg [31:0] root,
    output reg        done      // one clock pulse when root is ready
    );

    reg [63:0] rem   = 0;    // what is left of value
    reg [63:0] res   = 0;    // the root so far, shifted
    reg [63:0] bit_v = 0;    // the bit being tried (a power of 4)
    reg        busy  = 0;
    initial root = 0;
    initial done = 0;

    // Try one bit of the answer each clock, from the top down
    always @(posedge clk) begin
        done <= 0;
        if (rst) begin
            busy <= 0;
            root <= 0;
        end
        else if (start) begin
            rem   <= value;
            res   <= 0;
            bit_v <= 64'h4000_0000_0000_0000;
            busy  <= 1;
        end
        else if (busy) begin
            if (rem >= res + bit_v) begin
                rem <= rem - (res + bit_v);
                res <= (res >> 1) + bit_v;
            end
            else
                res <= res >> 1;
            bit_v <= bit_v >> 2;
            if (bit_v == 1) begin           // last bit
                busy <= 0;
                done <= 1;
                root <= (rem >= res + bit_v) ? ((res >> 1) + bit_v) : (res >> 1);
            end
        end
    end

endmodule
