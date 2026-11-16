`timescale 1ns / 1ps

module trade_controls #(
    parameter STABLE_CYCLES = 2_000_000
    )(
    input clk, rst,
    input [15:0] sw,
    output reg buy, sell,
    output [1:0] stock,
    output [10:0] order_dollars
    );

    (* ASYNC_REG = "TRUE" *) reg [15:0] sw_meta, sw_sync;
    reg [15:0] candidate, stable;
    reg [31:0] stable_count;

    assign stock = (stable[1:0] == 2'd3) ? 2'd2 : stable[1:0];
    assign order_dollars = {1'b0, stable[11:2]} + 11'd1;

    always @(posedge clk) begin
        if (rst) begin
            sw_meta <= 0;
            sw_sync <= 0;
            candidate <= 0;
            stable <= 0;
            stable_count <= 0;
            buy <= 0;
            sell <= 0;
        end else begin
            sw_meta <= sw;
            sw_sync <= sw_meta;
            buy <= 0;
            sell <= 0;

            if (sw_sync != candidate) begin
                candidate <= sw_sync;
                stable_count <= 0;
            end else if (candidate != stable) begin
                if (stable_count == STABLE_CYCLES - 1) begin
                    stable <= candidate;
                    buy <= candidate[15] && !stable[15];
                    sell <= candidate[12] && !stable[12];
                end else
                    stable_count <= stable_count + 1'b1;
            end
        end
    end
endmodule
