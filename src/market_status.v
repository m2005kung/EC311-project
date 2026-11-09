`timescale 1ns / 1ps
// market_status: market state and countdown from the current time.
// Combinational logic only. The market is open 9:30:00 to 15:59:59,
// Monday to Friday (holidays are out of scope).
//
// States on Monday to Friday:
//   00:00:00 - 08:29:59   CLOSED
//   08:30:00 - 09:29:59   OPENS_SOON
//   09:30:00 - 14:59:59   OPEN
//   15:00:00 - 15:59:59   CLOSING
//   16:00:00 - 23:59:59   CLOSED
// Saturday and Sunday: always CLOSED.
//
// Inputs:  hh, mm, ss, weekday   from the clock module
// Outputs: market_state   see the localparams below
//          market_open    1 when market_state is OPEN or CLOSING
//          cd_hh/cd_mm/cd_ss  countdown:
//              market closed -> time until the next open (9:30 on a weekday;
//                               can be more than 24 hours on a weekend)
//              market open   -> time until the close (16:00)

module market_status (
    input  wire [4:0] hh,
    input  wire [5:0] mm,
    input  wire [5:0] ss,
    input  wire [2:0] weekday,
    output reg  [1:0] market_state,
    output wire       market_open,
    output reg  [6:0] cd_hh,
    output reg  [5:0] cd_mm,
    output reg  [5:0] cd_ss
);

    // market_state values (screen_layout and top use the same numbers)
    localparam CLOSED     = 2'd0;  // after the close, on weekends, or more than one hour before the open
    localparam OPENS_SOON = 2'd1;  // less than one hour before the open
    localparam OPEN       = 2'd2;  // more than one hour before the close
    localparam CLOSING    = 2'd3;  // less than one hour before the close

    localparam OPEN_HH  = 9;
    localparam OPEN_MM  = 30;
    localparam CLOSE_HH = 16;

    assign market_open = (market_state == OPEN) || (market_state == CLOSING);

    // TODO:
    //   1. Find the state from hh, mm, and weekday.
    //   2. Find the countdown. Hint: subtract the times like long subtraction
    //      (seconds, then minutes, then hours, with a borrow), and add
    //      24 hours for each day until the next weekday open.
    //      Friday after 16:00 counts down to Monday 9:30 (65:30:00 at 16:00).
    always @* begin
        market_state = CLOSED;
        cd_hh        = 7'd0;
        cd_mm        = 6'd0;
        cd_ss        = 6'd0;
        if (weekday <= 3'd4) begin
            // TODO: Monday to Friday
        end else begin
            // TODO: Saturday or Sunday (closed; count down to Monday 9:30)
        end
    end

endmodule
