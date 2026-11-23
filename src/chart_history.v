`timescale 1ns / 1ps

// Price history for the chart, for each of the 3 indexes.
// Two memories (block RAM):
//   minutes: the last price in each minute of the session (minute 0 is
//            9:30, minute 389 is 15:59), for the 1h, 5h, and 1D views
//   seconds: the last price in each second, for the last 2048 seconds
//            (34 minutes), for the 1m, 5m, and 30m views. Second 0 is
//            9:30:00. The memory is a ring, so each entry keeps a tag
//            (the top bits of its second) to tell old entries from new.
//
// chart_view reads them through the rd_* ports, and gets the day's first
// and last minute and second for meta_index.
// If the clock goes back (a new replay), that index starts a new session.
module chart_history(
    input             clk,
    input             rst,
    input             price_update,     // one pulse from price_store
    input      [1:0]  update_index,
    input      [95:0] prices_flat,      // [32*i +: 32] = price of index i
    input      [4:0]  hh,               // board clock
    input      [5:0]  mm,
    input      [5:0]  ss,
    input             market_open,
    // Reads from chart_view (data comes one clock after the address)
    input      [10:0] rd_addr,          // {index, minute}
    output reg [31:0] rd_data,          // close of that minute, in cents
    input      [12:0] rd_sec_addr,      // {index, second mod 2048}
    output reg [35:0] rd_sec_data,      // {tag (second / 2048), price}
    // About the day so far, for meta_index
    input      [1:0]  meta_index,
    output            meta_has,         // 1 once this index has a price today
    output     [8:0]  meta_first,       // first minute with data
    output     [8:0]  meta_last,        // latest minute with data
    output     [14:0] meta_first_s,     // first second with data
    output     [14:0] meta_last_s       // latest second with data
    );

    // The memories
    reg [31:0] close_mem [0:2047];      // at {index, minute}
    reg [35:0] sec_mem   [0:8191];      // at {index, second mod 2048}

    always @(posedge clk) begin
        rd_data     <= close_mem[rd_addr];
        rd_sec_data <= sec_mem[rd_sec_addr];
    end

    // What we know about each index today
    reg        has     [0:2];
    reg [8:0]  first_m [0:2];
    reg [8:0]  last_m  [0:2];
    reg [14:0] first_s [0:2];
    reg [14:0] last_s  [0:2];

    assign meta_has     = has[meta_index];
    assign meta_first   = first_m[meta_index];
    assign meta_last    = last_m[meta_index];
    assign meta_first_s = first_s[meta_index];
    assign meta_last_s  = last_s[meta_index];

    // Minute and second of the session now: (hh * 60 + mm - 570), then * 60 + ss
    wire [10:0] now_min = {hh, 6'b0} - {hh, 2'b0} + mm;
    wire [8:0]  minute  = now_min - 11'd570;
    wire [14:0] second  = {minute, 6'b0} - {minute, 2'b0} + ss;

    wire [31:0] p = prices_flat[32*update_index +: 32];

    integer i;
    initial begin
        for (i = 0; i < 3; i = i + 1) begin
            has[i] = 0; first_m[i] = 0; last_m[i] = 0; first_s[i] = 0; last_s[i] = 0;
        end
        // Tag F never matches (the day has at most 23400 s, tag 11), so a
        // second with no price is skipped, not drawn as $0
        for (i = 0; i < 8192; i = i + 1)
            sec_mem[i] = {4'hF, 32'd0};
    end

    // Store each new price as the close of its minute and of its second
    always @(posedge clk) begin
        if (rst) begin
            for (i = 0; i < 3; i = i + 1)
                has[i] <= 0;
        end
        else if (price_update && market_open && update_index < 3) begin
            close_mem[{update_index, minute}]     <= p;
            sec_mem[{update_index, second[10:0]}] <= {second[14:11], p};
            if (!has[update_index] || second < last_s[update_index]) begin
                // New session: start this index over
                has[update_index]     <= 1;
                first_m[update_index] <= minute;
                first_s[update_index] <= second;
            end
            last_m[update_index] <= minute;
            last_s[update_index] <= second;
        end
    end

endmodule
