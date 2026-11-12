`timescale 1ns / 1ps

// Moving-average crossover trading (stretch goal).
// Keeps a short and a long running average of the watched index's price.
// Short average goes above the long average: pulse buy.
// Short average goes below the long average: pulse sell.
// The pulses go through ui_ctrl to portfolio, so trades are checked the same way.
// Each average is a running sum over a shift register. The window sizes are
// powers of 2, so the divide is a right shift by SHORT_LOG2 or LONG_LOG2.
module strategy #(
    parameter NUM_INDEXES = 3,
    parameter SHORT_LOG2  = 3,   // short window = 8 prices
    parameter LONG_LOG2   = 5    // long window = 32 prices
    )(
    input                           clk,
    input                           rst,
    input                           enable,        // 1 = make trades (auto mode on and market open)
    input      [1:0]                watch_index,   // the index to trade
    input                           price_valid,   // price_update from price_store
    input      [1:0]                price_index,   // update_index from price_store
    input      [32*NUM_INDEXES-1:0] prices_flat,   // [32*i +: 32] = price of index i, in cents
    output reg                      buy,           // one clock pulse
    output reg                      sell,          // one clock pulse
    output reg [1:0]                last_action    // 0 = none, 1 = buy, 2 = sell (for the screen)
    );

    localparam SHORT_N = 1 << SHORT_LOG2;
    localparam LONG_N  = 1 << LONG_LOG2;

    // Values for last_action
    localparam ACT_NONE = 2'd0;
    localparam ACT_BUY  = 2'd1;
    localparam ACT_SELL = 2'd2;

    wire [31:0] new_price = prices_flat[32*watch_index +: 32];

    reg [31:0]           history [0:LONG_N-1];   // last LONG_N prices, newest in [0]

    // Starting values at power-up
    reg [32+LONG_LOG2:0] short_sum = 0;
    reg [32+LONG_LOG2:0] long_sum = 0;
    reg [LONG_LOG2:0]    fill_count = 0;         // trade only after LONG_N prices
    reg                  short_above = 1'b0;     // short avg > long avg at the last price
    initial buy         = 1'b0;
    initial sell        = 1'b0;
    initial last_action = ACT_NONE;

    // TODO:
    //   1. On price_valid with price_index == watch_index: shift new_price into
    //      history, and update the sums:
    //        short_sum += new_price - history[SHORT_N-1]
    //        long_sum  += new_price - history[LONG_N-1]
    //   2. Compare (short_sum >> SHORT_LOG2) with (long_sum >> LONG_LOG2).
    //      When the result changes and enable is 1, pulse buy or sell and set last_action.
    //      Compare the new sums (after this price), and keep short_above up
    //      to date even when enable is 0, so turning auto mode on does not
    //      make a trade right away.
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
        end
        else begin
            buy  <= 1'b0;
            sell <= 1'b0;
            // TODO
        end
    end

endmodule
