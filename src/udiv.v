`timescale 1ns / 1ps

// Unsigned divider, one bit each clock.
// quotient = num / den. chart_view uses it once a frame to scale the chart.
// Dividing by 0 gives all ones.
module udiv #(parameter NUM_WIDTH = 32) (
    input             clk,
    input             rst,
    input             start,    // one clock pulse, with num and den
    input      [NUM_WIDTH-1:0] num,
    input      [31:0] den,
    output reg [NUM_WIDTH-1:0] quotient,
    output reg        done      // one clock pulse when quotient is ready
    );

    reg [NUM_WIDTH-1:0] n     = 0;    // bits of num not used yet
    reg [31:0] d     = 0;
    reg [32:0] rem   = 0;
    reg [NUM_WIDTH-1:0] q     = 0;
    reg [$clog2(NUM_WIDTH)-1:0] count = 0;
    reg        busy  = 0;
    initial quotient = 0;
    initial done     = 0;

    // Long division: bring down one bit, subtract if it fits
    wire [32:0] trial = {rem[31:0], n[NUM_WIDTH-1]};

    always @(posedge clk) begin
        done <= 0;
        if (rst) begin
            busy     <= 0;
            quotient <= 0;
        end
        else if (start) begin
            n     <= num;
            d     <= den;
            rem   <= 0;
            q     <= 0;
            count <= 0;
            busy  <= 1;
        end
        else if (busy) begin
            if (trial >= {1'b0, d}) begin
                rem <= trial - {1'b0, d};
                q   <= {q[NUM_WIDTH-2:0], 1'b1};
            end
            else begin
                rem <= trial;
                q   <= {q[NUM_WIDTH-2:0], 1'b0};
            end
            n     <= n << 1;
            count <= count + 1;
            if (count == NUM_WIDTH - 1) begin
                busy     <= 0;
                done     <= 1;
                quotient <= {q[NUM_WIDTH-2:0], (trial >= {1'b0, d})};
            end
        end
    end

endmodule
