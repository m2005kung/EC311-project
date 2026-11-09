`timescale 1ns / 1ps
// clock: New York (Eastern) time of day and day of the week.
// Counts one second on each sec_tick. The host can set the time with a
// time-sync packet (see packet_parser), so the clock matches the replayed data.
//
// Inputs:  sec_tick    one-cycle pulse, one time each second (or faster in demo mode)
//          set_valid   one-cycle pulse: load set_hh/set_mm/set_ss/set_weekday
// Outputs: hh (0-23), mm (0-59), ss (0-59)
//          weekday     0 = Monday ... 4 = Friday, 5 = Saturday, 6 = Sunday

module clock #(
    parameter RESET_HH      = 9,   // time after reset: 9:29:50 on a Monday,
    parameter RESET_MM      = 29,  // so the market opens 10 s after reset
    parameter RESET_SS      = 50,
    parameter RESET_WEEKDAY = 0
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       sec_tick,
    input  wire       set_valid,
    input  wire [4:0] set_hh,
    input  wire [5:0] set_mm,
    input  wire [5:0] set_ss,
    input  wire [2:0] set_weekday,
    output reg  [4:0] hh,
    output reg  [5:0] mm,
    output reg  [5:0] ss,
    output reg  [2:0] weekday
);

    // TODO:
    //   1. If set_valid, load the set_* values (set_valid wins over sec_tick).
    //   2. On sec_tick, add one second: ss 59 -> 0 adds one to mm,
    //      mm 59 -> 0 adds one to hh, hh 23 -> 0 adds one to weekday,
    //      weekday 6 -> 0.
    always @(posedge clk) begin
        if (rst) begin
            hh      <= RESET_HH;
            mm      <= RESET_MM;
            ss      <= RESET_SS;
            weekday <= RESET_WEEKDAY;
        end else begin
            // TODO
        end
    end

endmodule
