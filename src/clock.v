`timescale 1ns / 1ps

// New York (Eastern) time of day and day of the week.
// Adds one second on each sec_tick. The host can set the time with a
// time-sync packet, so the clock matches the replayed price data.
// Time counting is based on Dylan's market_clock.
module clock #(
    parameter RESET_HH      = 9,    // time after reset is Monday 9:29:50,
    parameter RESET_MM      = 29,   // so the market opens 10 s after reset
    parameter RESET_SS      = 50,
    parameter RESET_WEEKDAY = 0
    )(
    input            clk,
    input            rst,           // active-high, synchronous
    input            sec_tick,      // one pulse each second (60 each second in demo mode)
    input            set_valid,     // one pulse: load the set_* values
    input      [4:0] set_hh,
    input      [5:0] set_mm,
    input      [5:0] set_ss,
    input      [2:0] set_weekday,
    output reg [4:0] hh,            // 0-23
    output reg [5:0] mm,            // 0-59
    output reg [5:0] ss,            // 0-59
    output reg [2:0] weekday        // 0 = Monday ... 4 = Friday, 5 = Saturday, 6 = Sunday
    );

    // Starting values at power-up
    initial begin
        hh      = RESET_HH;
        mm      = RESET_MM;
        ss      = RESET_SS;
        weekday = RESET_WEEKDAY;
    end

    // High when each part is about to roll over
    wire ss_wrap = (ss == 6'd59);
    wire mm_wrap = (mm == 6'd59);
    wire hh_wrap = (hh == 5'd23);
    wire wd_wrap = (weekday == 3'd6);   // Sunday goes back to Monday

    // Count the time. A time sync wins over sec_tick.
    always @(posedge clk) begin
        if (rst) begin
            hh      <= RESET_HH;
            mm      <= RESET_MM;
            ss      <= RESET_SS;
            weekday <= RESET_WEEKDAY;
        end
        else if (set_valid) begin
            hh      <= set_hh;
            mm      <= set_mm;
            ss      <= set_ss;
            weekday <= set_weekday;
        end
        else if (sec_tick) begin
            ss <= ss_wrap ? 6'd0 : ss + 1'b1;
            if (ss_wrap) begin
                mm <= mm_wrap ? 6'd0 : mm + 1'b1;
                if (mm_wrap) begin
                    hh <= hh_wrap ? 5'd0 : hh + 1'b1;
                    if (hh_wrap)
                        weekday <= wd_wrap ? 3'd0 : weekday + 1'b1;
                end
            end
        end
    end

endmodule
