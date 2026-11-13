`timescale 1ns / 1ps

// Holds the latest price of each index.
// While freeze is high (market closed), new prices are ignored, so the
// last price (the overnight price) stays on the screen.
// prices_flat[32*i +: 32] is the price of index i, in cents.
module price_store #(
    parameter NUM_INDEXES = 3,
    // Prices after reset (cents), so the screen shows numbers before data arrives
    parameter [31:0] RESET_PRICE_0 = 32'd600000,    // S&P 500  $6,000.00
    parameter [31:0] RESET_PRICE_1 = 32'd2000000,   // NASDAQ  $20,000.00
    parameter [31:0] RESET_PRICE_2 = 32'd4500000    // Dow     $45,000.00
    )(
    input                           clk,
    input                           rst,
    input                           freeze,         // 1 = ignore new prices
    input                           price_valid,    // from packet_parser
    input      [1:0]                price_index,    // from packet_parser
    input      [31:0]               price_cents,    // from packet_parser
    output     [32*NUM_INDEXES-1:0] prices_flat,
    output reg                      price_update,   // one clock pulse after a stored price changes
    output reg [1:0]                update_index    // which index price_update is for
    );

    reg [31:0] price [0:NUM_INDEXES-1];

    // Starting values at power-up
    initial price_update = 1'b0;
    initial update_index = 2'd0;

    // Pack the prices into one flat bus
    genvar i;
    generate
        for (i = 0; i < NUM_INDEXES; i = i + 1) begin : g_flat
            assign prices_flat[32*i +: 32] = price[i];
        end
    endgenerate

    // On price_valid, when freeze is low and price_index < NUM_INDEXES,
    // store price_cents in price[price_index], pulse price_update,
    // and set update_index.
    always @(posedge clk) begin
        if (rst) begin
            price[0]     <= RESET_PRICE_0;
            price[1]     <= RESET_PRICE_1;
            price[2]     <= RESET_PRICE_2;
            price_update <= 1'b0;
            update_index <= 2'd0;
        end
        else begin
            price_update <= 1'b0;
            if (price_valid && !freeze && price_index < NUM_INDEXES) begin
                price[price_index] <= price_cents;
                price_update       <= 1'b1;
                update_index       <= price_index;
            end
        end
    end

endmodule
