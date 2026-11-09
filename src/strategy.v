`timescale 1ns / 1ps
// strategy (stretch goal): moving-average crossover trading.
// Keeps a short and a long running average of the watched index's price.
//   Short average goes above the long average -> pulse buy.
//   Short average goes below the long average -> pulse sell.
// The pulses go through ui_ctrl to portfolio, so trade validation stays the same.
//
// Each average is a running sum over a shift register. The window sizes are
// powers of 2, so the divide is a right shift by SHORT_LOG2 or LONG_LOG2.
//
// Inputs:  enable        1 = make trades (auto mode on and market open)
//          watch_index   the index to trade
//          price_valid, price_index   from price_store (price_update, update_index)
//          prices_flat   [32*i +: 32] = price of index i, in cents
// Outputs: buy, sell     one-cycle pulses
//          last_action   0 = none, 1 = buy, 2 = sell (for the screen)

module strategy #(
    parameter NUM_INDEXES = 3,
    parameter SHORT_LOG2  = 3,   // short window = 8 prices
    parameter LONG_LOG2   = 5    // long window = 32 prices
) (
    input  wire                      clk,
    input  wire                      rst,
    input  wire                      enable,
    input  wire [1:0]                watch_index,
    input  wire                      price_valid,
    input  wire [1:0]                price_index,
    input  wire [32*NUM_INDEXES-1:0] prices_flat,
    output reg                       buy,
    output reg                       sell,
    output reg  [1:0]                last_action
);

    localparam SHORT_N = 1 << SHORT_LOG2;
    localparam LONG_N  = 1 << LONG_LOG2;

    localparam ACT_NONE = 2'd0;
    localparam ACT_BUY  = 2'd1;
    localparam ACT_SELL = 2'd2;

    wire [31:0] new_price = prices_flat[32*watch_index +: 32];

    reg [31:0]           history [0:LONG_N-1];  // last LONG_N prices, newest in [0]
    reg [32+LONG_LOG2:0] short_sum;
    reg [32+LONG_LOG2:0] long_sum;
    reg [LONG_LOG2:0]    fill_count;            // trade only after LONG_N prices
    reg                  short_above;           // short avg > long avg at the last price

    // TODO:
    //   1. On price_valid with price_index == watch_index: shift new_price into
    //      history, and update the sums:
    //        short_sum += new_price - history[SHORT_N-1]
    //        long_sum  += new_price - history[LONG_N-1]
    //   2. Compare (short_sum >> SHORT_LOG2) with (long_sum >> LONG_LOG2).
    //      When the result changes and enable is 1, pulse buy or sell and set last_action.
    //      Compare the new sums (after this price), and keep short_above up
    //      to date even when enable is 0, so turning auto mode on does not
    //      make a trade at once.
    //   3. Clear the history and sums when watch_index changes.
    integer k;
    always @(posedge clk) begin
        if (rst) begin
            short_sum   <= 0;
            long_sum    <= 0;
            fill_count  <= 0;
            short_above <= 1'b0;
            buy         <= 1'b0;
            sell        <= 1'b0;
            last_action <= ACT_NONE;
            for (k = 0; k < LONG_N; k = k + 1)
                history[k] <= 32'd0;
        end else begin
            buy  <= 1'b0;
            sell <= 1'b0;
            // TODO
        end
    end

endmodule
