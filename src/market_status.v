`timescale 1ns / 1ps

// Market status: market state and countdown from the current time.
// Combinational logic only. The market is open 9:30:00 to 15:59:59,
// Monday to Friday (holidays are out of scope).
//
//   Monday to Friday                 Saturday and Sunday
//   00:00:00 - 08:29:59  CLOSED      always CLOSED
//   08:30:00 - 09:29:59  OPENS_SOON
//   09:30:00 - 14:59:59  OPEN
//   15:00:00 - 15:59:59  CLOSING
//   16:00:00 - 23:59:59  CLOSED
//
// Countdown = target - now + 24 h for each day until the target
//   market open   -> target is 16:00:00 today
//   market closed -> target is 9:30:00 on the next weekday
// Done as long subtraction (seconds, then minutes, then hours, with a
// borrow), so the hardware needs no divider. Based on Dylan's market_clock.
module market_status(
    input      [4:0] hh,
    input      [5:0] mm,
    input      [5:0] ss,
    input      [2:0] weekday,            // 0 = Monday ... 6 = Sunday
    output reg [1:0] market_state,
    output           market_open,        // 1 when OPEN or CLOSING
    output reg [6:0] cd_hh,              // up to 65 (Friday 16:00 -> Monday 9:30)
    output reg [5:0] cd_mm,
    output reg [5:0] cd_ss
    );

    // market_state values (screen_layout and top use the same numbers)
    localparam CLOSED     = 2'd0;
    localparam OPENS_SOON = 2'd1;        // less than one hour before the open
    localparam OPEN       = 2'd2;
    localparam CLOSING    = 2'd3;        // less than one hour before the close

    localparam OPEN_HH  = 5'd9;
    localparam OPEN_MM  = 6'd30;
    localparam CLOSE_HH = 5'd16;

    // ---------- Where are we in the day ----------
    wire weekend     = (weekday >= 3'd5);
    wire before_open = (hh < OPEN_HH) || (hh == OPEN_HH && mm < OPEN_MM);
    wire after_close = (hh >= CLOSE_HH);
    wire hour_to_open  = (hh == OPEN_HH - 1 && mm >= OPEN_MM) ||
                         (hh == OPEN_HH     && mm <  OPEN_MM);   // 8:30 - 9:29
    wire hour_to_close = (hh == CLOSE_HH - 1);                    // 15:00 - 15:59
    wire in_session  = !weekend && !before_open && !after_close;

    assign market_open = (market_state == OPEN) || (market_state == CLOSING);

    // ---------- Market state ----------
    always @(*) begin
        if (in_session)
            market_state = hour_to_close ? CLOSING : OPEN;
        else
            market_state = (!weekend && hour_to_open) ? OPENS_SOON : CLOSED;
    end

    // ---------- Days until the next open (market closed) ----------
    reg [1:0] days;
    always @(*) begin
        case (weekday)
            3'd4:    days = after_close ? 2'd3 : 2'd0;   // Friday evening -> Monday
            3'd5:    days = 2'd2;                         // Saturday -> Monday
            3'd6:    days = 2'd1;                         // Sunday -> Monday
            default: days = after_close ? 2'd1 : 2'd0;   // Monday to Thursday
        endcase
    end

    // ---------- Countdown target ----------
    wire [4:0] target_hh = in_session ? CLOSE_HH : OPEN_HH;
    wire [5:0] target_mm = in_session ? 6'd0     : OPEN_MM;
    wire [6:0] extra_hh  = in_session ? 7'd0     : days * 7'd24;

    // ---------- Long subtraction: target - now ----------
    wire       borrow_s  = (ss != 6'd0);                // 0 s - ss needs a borrow
    wire [6:0] mm_needed = mm + borrow_s;               // minutes to take away (0-60)
    wire       borrow_m  = (target_mm < mm_needed);

    always @(*) begin
        cd_ss = borrow_s ? 6'd60 - ss : 6'd0;
        cd_mm = borrow_m ? target_mm + 7'd60 - mm_needed
                         : target_mm - mm_needed;
        cd_hh = extra_hh + target_hh - hh - borrow_m;
    end

endmodule
