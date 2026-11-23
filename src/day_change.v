`timescale 1ns / 1ps

// Change of each index since the market opened, for the V11 screen.
// The first price of each index after the open is saved as its open price.
// Then the change in cents and in hundredths of a percent are worked out
// for SPY, QQQ, and DIA in turn, with the divider (about 45 clocks each).
// The open prices are cleared when the market goes to OPENS SOON.
module day_change(
    input             clk,
    input             rst,
    input      [1:0]  market_state,   // 1 = opens soon (clears the open prices)
    input             market_open,
    input             price_update,   // one clock pulse: a new price is stored
    input      [1:0]  update_index,
    input      [95:0] prices_flat,    // cents, {DIA, QQQ, SPY}
    output reg [2:0]  has_open,       // the index has an open price
    output reg [2:0]  down,           // the price is below the open
    output     [71:0] cents_flat,     // size of the change in cents, 24 bits each
    output     [47:0] bp_flat         // size of the change in 0.01 %, 16 bits each
    );

    localparam S_LOAD  = 2'd0;
    localparam S_MUL   = 2'd1;
    localparam S_START = 2'd2;
    localparam S_WAIT  = 2'd3;

    // Starting values at power-up
    reg [31:0] open_price [0:2];
    reg [23:0] cents [0:2];
    reg [15:0] bp [0:2];
    reg [1:0]  state = S_LOAD;
    reg [1:0]  idx   = 0;          // index being worked out
    reg [31:0] diff  = 0;          // size of the change in cents
    reg        neg   = 0;
    reg [39:0] num   = 0;          // diff * 10000 + open / 2 (to round)
    reg        start = 0;
    integer i;
    initial begin
        has_open = 0;
        down     = 0;
        for (i = 0; i < 3; i = i + 1) begin
            open_price[i] = 0; cents[i] = 0; bp[i] = 0;
        end
    end

    assign cents_flat = {cents[2], cents[1], cents[0]};
    assign bp_flat    = {bp[2], bp[1], bp[0]};

    wire [31:0] price = prices_flat[32*idx +: 32];
    wire [31:0] open  = open_price[idx];

    wire [39:0] quotient;
    wire        done;
    udiv #(.NUM_WIDTH(40)) u_div (clk, rst, start, num, open, quotient, done);

    // Open prices
    always @(posedge clk) begin
        if (rst || market_state == 2'd1)
            has_open <= 0;
        else if (price_update && market_open && update_index < 3 && !has_open[update_index]) begin
            open_price[update_index] <= prices_flat[32*update_index +: 32];
            has_open[update_index]   <= 1;
        end
    end

    // Change of one index at a time
    always @(posedge clk) begin
        start <= 0;
        if (rst) begin
            state <= S_LOAD;
            idx   <= 0;
        end
        else begin
            case (state)
                S_LOAD: begin
                    neg   <= price < open;
                    diff  <= (price < open) ? open - price : price - open;
                    state <= S_MUL;
                end
                S_MUL: begin
                    num   <= diff * 40'd10000 + (open >> 1);
                    state <= S_START;
                end
                S_START: begin
                    if (!has_open[idx] || open == 0) begin
                        // Nothing to show yet: zero, then the next index
                        cents[idx] <= 0;
                        bp[idx]    <= 0;
                        down[idx]  <= 0;
                        idx        <= (idx == 2) ? 2'd0 : idx + 1'b1;
                        state      <= S_LOAD;
                    end
                    else begin
                        start <= 1;
                        state <= S_WAIT;
                    end
                end
                S_WAIT: begin
                    if (done) begin
                        cents[idx] <= (diff > 24'hFFFFFF) ? 24'hFFFFFF : diff[23:0];
                        bp[idx]    <= (quotient > 40'hFFFF) ? 16'hFFFF : quotient[15:0];
                        down[idx]  <= neg;
                        idx        <= (idx == 2) ? 2'd0 : idx + 1'b1;
                        state      <= S_LOAD;
                    end
                end
            endcase
        end
    end

endmodule
