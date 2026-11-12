`timescale 1ns / 1ps

// Turns button presses and switches into trade requests.
// In auto mode the strategy module makes the buy and sell requests,
// and the buy and sell buttons do nothing.
// The same portfolio logic runs in both modes.
module ui_ctrl #(
    parameter NUM_INDEXES = 3
    )(
    input             clk,
    input             rst,
    input             btn_prev,      // one clock pulse, previous index
    input             btn_next,      // one clock pulse, next index
    input             btn_buy,       // one clock pulse
    input             btn_sell,      // one clock pulse
    input      [1:0]  sw_qty,        // fast-buy preset: 0 -> 1, 1 -> 5, 2 -> 10, 3 -> 25 units
    input             sw_sell_all,   // 1 = a sell sells all units of the index
    input             auto_mode,     // 1 = use auto_buy / auto_sell, not the buttons
    input             auto_buy,      // one clock pulse from strategy
    input             auto_sell,     // one clock pulse from strategy
    output reg [1:0]  sel_index,     // selected index (0, 1, 2), wraps around
    output     [15:0] qty,           // units for the next trade
    output            sell_all,      // goes to portfolio
    output            buy_req,       // one clock pulse to portfolio
    output            sell_req       // one clock pulse to portfolio
    );

    // Quantity presets
    localparam QTY_0 = 16'd1;
    localparam QTY_1 = 16'd5;
    localparam QTY_2 = 16'd10;
    localparam QTY_3 = 16'd25;

    // Starting value at power-up
    initial sel_index = 2'd0;

    // TODO: pick qty from sw_qty (QTY_0 to QTY_3)
    assign qty = QTY_0;

    // TODO:
    //   1. Index select: btn_next adds one, btn_prev takes one away, and both
    //      wrap around (2 -> 0, 0 -> 2). Optional: lock the index in auto mode.
    //   2. buy_req / sell_req: the buttons in manual mode, auto_buy / auto_sell
    //      in auto mode.
    always @(posedge clk) begin
        if (rst)
            sel_index <= 2'd0;
        else begin
            // TODO
        end
    end

    assign sell_all = sw_sell_all;
    assign buy_req  = 1'b0;   // TODO
    assign sell_req = 1'b0;   // TODO

endmodule
