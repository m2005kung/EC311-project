`timescale 1ns / 1ps

// Price history for the chart, for each of the 3 indexes.
// Each new price becomes the close of the current minute of the session
// (minute 0 is 9:30, minute 389 is 15:59), stored in block RAM.
//
// chart_view reads the closes through rd_addr / rd_data, and gets the
// day's first and last minute and its low and high for meta_index.
// If the clock goes back (a new replay), that index starts a new session.
module chart_history(
    input             clk,
    input             rst,
    input             price_update,     // one pulse from price_store
    input      [1:0]  update_index,
    input      [95:0] prices_flat,      // [32*i +: 32] = price of index i
    input      [4:0]  hh,               // board clock
    input      [5:0]  mm,
    input             market_open,
    // Reads from chart_view (data comes one clock after the address)
    input      [10:0] rd_addr,          // {index, minute}
    output reg [31:0] rd_data,          // close of that minute, in cents
    // About the day so far, for meta_index
    input      [1:0]  meta_index,
    output            meta_has,         // 1 once this index has a price today
    output     [8:0]  meta_first,       // first minute with data
    output     [8:0]  meta_last,        // latest minute with data
    output     [31:0] meta_min,         // lowest price today
    output     [31:0] meta_max          // highest price today
    );

    // The closes (block RAM), at {index, minute}
    reg [31:0] close_mem [0:2047];

    always @(posedge clk)
        rd_data <= close_mem[rd_addr];

    // What we know about each index today
    reg        has     [0:2];
    reg [8:0]  first_m [0:2];
    reg [8:0]  last_m  [0:2];
    reg [31:0] day_min [0:2];
    reg [31:0] day_max [0:2];

    assign meta_has   = has[meta_index];
    assign meta_first = first_m[meta_index];
    assign meta_last  = last_m[meta_index];
    assign meta_min   = day_min[meta_index];
    assign meta_max   = day_max[meta_index];

    // Minute of the session now: hh * 60 + mm - 570
    wire [10:0] now_min = {hh, 6'b0} - {hh, 2'b0} + mm;
    wire [8:0]  minute  = now_min - 11'd570;

    wire [31:0] p = prices_flat[32*update_index +: 32];

    integer i;
    initial begin
        for (i = 0; i < 3; i = i + 1) begin
            has[i] = 0; first_m[i] = 0; last_m[i] = 0; day_min[i] = 0; day_max[i] = 0;
        end
    end

    // Store each new price as the close of its minute
    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 3; i = i + 1)
                has[i] <= 0;
        end
        else if (price_update && market_open && update_index < 3) begin
            close_mem[{update_index, minute}] <= p;
            if (!has[update_index] || minute < last_m[update_index]) begin
                // New session: start this index over
                has[update_index]     <= 1;
                first_m[update_index] <= minute;
                day_min[update_index] <= p;
                day_max[update_index] <= p;
            end
            else begin
                if (p < day_min[update_index]) day_min[update_index] <= p;
                if (p > day_max[update_index]) day_max[update_index] <= p;
            end
            last_m[update_index] <= minute;
        end
    end

endmodule
