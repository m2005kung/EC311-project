`timescale 1ns / 1ps
// ui_ctrl: turns button presses and switches into trade requests.
// In auto mode, the strategy module makes the buy and sell requests, and
// the buy/sell buttons do nothing. The same portfolio logic runs in both modes.
//
// Inputs:  btn_prev, btn_next   one-cycle pulses: select the previous/next index
//          btn_buy, btn_sell    one-cycle pulses from the buttons
//          sw_qty               fast-buy preset: 0 -> 1, 1 -> 5, 2 -> 10, 3 -> 25 units
//          sw_sell_all          1 = a sell sells all units of the selected index
//          auto_mode            1 = use auto_buy / auto_sell, not the buttons
//          auto_buy, auto_sell  one-cycle pulses from the strategy module
// Outputs: sel_index            selected index (0, 1, 2), wraps around
//          qty                  units for the next trade
//          sell_all             passed to portfolio
//          buy_req, sell_req    one-cycle pulses to portfolio

module ui_ctrl #(
    parameter NUM_INDEXES = 3
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        btn_prev,
    input  wire        btn_next,
    input  wire        btn_buy,
    input  wire        btn_sell,
    input  wire [1:0]  sw_qty,
    input  wire        sw_sell_all,
    input  wire        auto_mode,
    input  wire        auto_buy,
    input  wire        auto_sell,
    output reg  [1:0]  sel_index,
    output wire [15:0] qty,
    output wire        sell_all,
    output wire        buy_req,
    output wire        sell_req
);

    localparam QTY_0 = 16'd1;
    localparam QTY_1 = 16'd5;
    localparam QTY_2 = 16'd10;
    localparam QTY_3 = 16'd25;

    // TODO: pick qty from sw_qty (QTY_0 to QTY_3)
    assign qty = QTY_0;

    // TODO:
    //   1. Index select: btn_next adds one, btn_prev subtracts one, and both
    //      wrap around (2 -> 0, 0 -> 2). Optional: lock the index in auto mode.
    //   2. buy_req / sell_req: the buttons in manual mode, auto_buy / auto_sell
    //      in auto mode.
    always @(posedge clk) begin
        if (rst) begin
            sel_index <= 2'd0;
        end else begin
            // TODO
        end
    end

    assign sell_all = sw_sell_all;
    assign buy_req  = 1'b0;  // TODO
    assign sell_req = 1'b0;  // TODO

endmodule
