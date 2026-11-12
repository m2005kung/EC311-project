`timescale 1ns / 1ps

// Total value and profit or loss. Combinational logic only.
//   total_value = cash + sum of (holding[i] * price[i])
//   pnl         = total_value - START_CASH   (signed, cents)
//   pnl_pct_bp  = pnl * 10000 / START_CASH   (signed, hundredths of a percent,
//                                             so 123 means +1.23%)
// START_CASH must be the same as in portfolio.
module portfolio_value #(
    parameter NUM_INDEXES = 3,
    parameter [31:0] START_CASH = 32'd10_000_000
    )(
    input      [31:0]               cash,            // from portfolio
    input      [16*NUM_INDEXES-1:0] holdings_flat,   // from portfolio
    input      [32*NUM_INDEXES-1:0] prices_flat,     // from price_store
    output reg [31:0]               total_value,
    output reg [31:0]               pnl,
    output reg [15:0]               pnl_pct_bp
    );

    // TODO:
    //   1. Add up the market value of each holding, then add cash.
    //   2. Take away START_CASH for pnl. Use signed math ($signed).
    //   3. Find pnl_pct_bp. With the default START_CASH it is $signed(pnl) / 1000.
    //      Do not write pnl * 10000 / START_CASH directly: START_CASH is
    //      unsigned (so the math becomes unsigned), and the product can
    //      overflow 32 bits. Use 48-bit signed math if START_CASH changes.
    always @(*) begin
        total_value = cash;
        pnl         = 32'd0;
        pnl_pct_bp  = 16'd0;
    end

endmodule
