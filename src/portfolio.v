`timescale 1ns / 1ps
// portfolio: cash, holdings, and trade validation.
// All money is in whole cents. Holdings are whole units.
//
// A buy of qty units of index sel_index costs qty * price.
//   Reject it if the cost is more than cash, or if the market is closed.
// A sell gives qty * price back (all units if sell_all is 1).
//   Reject it if qty is more than the holding, or if the market is closed.
//
// Inputs:  buy, sell      one-cycle pulses from ui_ctrl
//          sel_index, qty, sell_all
//          market_open    trades are allowed only when this is 1
//          prices_flat    [32*i +: 32] = price of index i, in cents
// Outputs: cash           in cents
//          holdings_flat  [16*i +: 16] = units of index i
//          trade_done     one-cycle pulse when a trade happens
//          trade_rejected one-cycle pulse when a trade is refused

module portfolio #(
    parameter NUM_INDEXES = 3,
    // $100,000.00. Smaller amounts cannot buy one unit of an index (the Dow is about $45,000).
    parameter [31:0] START_CASH = 32'd10_000_000
) (
    input  wire                      clk,
    input  wire                      rst,
    input  wire                      buy,
    input  wire                      sell,
    input  wire [1:0]                sel_index,
    input  wire [15:0]               qty,
    input  wire                      sell_all,
    input  wire                      market_open,
    input  wire [32*NUM_INDEXES-1:0] prices_flat,
    output reg  [31:0]               cash,
    output wire [16*NUM_INDEXES-1:0] holdings_flat,
    output reg                       trade_done,
    output reg                       trade_rejected
);

    reg [15:0] holding [0:NUM_INDEXES-1];

    genvar i;
    generate
        for (i = 0; i < NUM_INDEXES; i = i + 1) begin : g_flat
            assign holdings_flat[16*i +: 16] = holding[i];
        end
    endgenerate

    // Price and holding of the selected index
    wire [31:0] sel_price   = prices_flat[32*sel_index +: 32];
    wire [15:0] sel_holding = holding[sel_index];

    // TODO: find the trade size and value.
    //   sell_qty   = sell_all ? sel_holding : qty
    //   buy_cost   = qty * sel_price
    //   sell_value = sell_qty * sel_price
    // Use 48 bits for the products, so a big trade cannot overflow and look cheap.
    wire [15:0] sell_qty   = qty;    // TODO
    wire [47:0] buy_cost   = 48'd0;  // TODO
    wire [47:0] sell_value = 48'd0;  // TODO

    // TODO: on buy or sell, check the trade. If it is good, update cash and
    //   holding[sel_index] and pulse trade_done. If not, pulse trade_rejected.
    integer k;
    always @(posedge clk) begin
        if (rst) begin
            cash           <= START_CASH;
            trade_done     <= 1'b0;
            trade_rejected <= 1'b0;
            for (k = 0; k < NUM_INDEXES; k = k + 1)
                holding[k] <= 16'd0;
        end else begin
            trade_done     <= 1'b0;
            trade_rejected <= 1'b0;
            // TODO
        end
    end

endmodule
