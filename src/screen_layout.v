`timescale 1ns / 1ps
// screen_layout: decides which character goes in each cell of the 80 x 30
// text screen, and its color. Combinational logic only.
// vga_text asks for one cell (char_col, char_row) at a time.
//
// Layout. Rows 1-10 (the market part) are done; the portfolio rows are TODO.
//
//   row  1   WALL STREET TRADING CLOCK
//   row  3   NEW YORK  09:31:05  MON
//   row  4   MARKET: OPEN          CLOSES IN 06:28:55
//   row  7     INDEX                    PRICE
//   row  8     SPY  S&P 500         $601.23
//   row  9     QQQ  NASDAQ-100      $533.66
//   row 10     DIA  DOW JONES       $430.52
//   (TODO)   OWNED column, the ">" marker for sel_index, and rows 13-19:
//   row 13   CASH          $94,912.10
//   row 14   VALUE         $100,174.44
//   row 15   P/L           +$174.44   +0.17%
//   row 18   QTY: 10       SELL ALL: OFF
//   row 19   AUTO: ON      LAST: BUY
//
// Column positions:
//   row 3: time in columns 10-17, weekday in 20-22
//   row 4: state in 8-17, "CLOSES IN" / "OPENS IN" in 22-31, countdown in 32-39
//   rows 8-10: name in 2-16, price right-aligned in 18-31 (up to $99,999,999.99)
// (tb_screen_layout checks these positions; update both together.)
//
// Hints:
//   - Fixed text: a case on char_row, then index into a string, for example
//     localparam [8*25-1:0] TITLE = "WALL STREET TRADING CLOCK";
//     (the first letter is in the top byte).
//   - Numbers: convert with bin_to_bcd, then the ASCII code is 8'h30 + digit.
//   - Prices are in cents: put the '.' before the last two digits.
//   - Use the ASCII code 8'h20 (space) for empty cells.
//   - market_state: 0 CLOSED, 1 OPENS SOON, 2 OPEN, 3 CLOSING (market_status).
//   - pnl and pnl_pct_bp are signed: show '-' and the absolute value.
//
// Inputs:  char_col (0-79), char_row (0-29), and all the data to show
// Outputs: char_code   ASCII code of the character in that cell
//          char_color  12-bit color {r, g, b} for that character

module screen_layout #(
    parameter NUM_INDEXES = 3
) (
    input  wire [6:0]                char_col,
    input  wire [4:0]                char_row,
    // Clock and market
    input  wire [4:0]                hh,
    input  wire [5:0]                mm,
    input  wire [5:0]                ss,
    input  wire [2:0]                weekday,
    input  wire [1:0]                market_state,
    input  wire [6:0]                cd_hh,
    input  wire [5:0]                cd_mm,
    input  wire [5:0]                cd_ss,
    // Prices and portfolio
    input  wire [32*NUM_INDEXES-1:0] prices_flat,
    input  wire [16*NUM_INDEXES-1:0] holdings_flat,
    input  wire [1:0]                sel_index,
    input  wire [15:0]               qty,
    input  wire                      sell_all,
    input  wire [31:0]               cash,
    input  wire [31:0]               total_value,
    input  wire [31:0]               pnl,          // signed
    input  wire [15:0]               pnl_pct_bp,   // signed
    // Automatic trading (stretch goal)
    input  wire                      auto_mode,
    input  wire [1:0]                auto_last_action,
    // To vga_text
    output reg  [7:0]                char_code,
    output reg  [11:0]               char_color
);

    localparam [7:0]  SPACE = 8'h20;

    localparam [11:0] WHITE  = 12'hFFF;
    localparam [11:0] GREEN  = 12'h0F0;
    localparam [11:0] RED    = 12'hF00;
    localparam [11:0] YELLOW = 12'hFF0;
    localparam [11:0] CYAN   = 12'h0FF;

    localparam [8*25-1:0] TITLE = "WALL STREET TRADING CLOCK";

    // ---------- Numbers to decimal digits ----------
    wire [7:0] hh_bcd, mm_bcd, ss_bcd, cdh_bcd, cdm_bcd, cds_bcd;

    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_hh (.bin({2'b00, hh}),   .bcd(hh_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_mm (.bin({1'b0, mm}),    .bcd(mm_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_ss (.bin({1'b0, ss}),    .bcd(ss_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_ch (.bin(cd_hh),         .bcd(cdh_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_cm (.bin({1'b0, cd_mm}), .bcd(cdm_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_cs (.bin({1'b0, cd_ss}), .bcd(cds_bcd));

    wire [39:0] p0_bcd, p1_bcd, p2_bcd;  // 10 digits each

    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p0 (.bin(prices_flat[31:0]),  .bcd(p0_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p1 (.bin(prices_flat[63:32]), .bcd(p1_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p2 (.bin(prices_flat[95:64]), .bcd(p2_bcd));

    // ---------- Helpers: one character of a field ----------
    // Character i (0 = leftmost) of a string that is len characters long
    function [7:0] text_at(input [8*32-1:0] str, input [5:0] len, input [6:0] i);
        text_at = str[8*(len - 1 - i) +: 8];
    endfunction

    // Character i of "HH:MM:SS" from three BCD pairs
    function [7:0] hms_at(input [7:0] h, input [7:0] m, input [7:0] s, input [2:0] i);
        case (i)
            3'd0: hms_at = 8'h30 + h[7:4];
            3'd1: hms_at = 8'h30 + h[3:0];
            3'd3: hms_at = 8'h30 + m[7:4];
            3'd4: hms_at = 8'h30 + m[3:0];
            3'd6: hms_at = 8'h30 + s[7:4];
            3'd7: hms_at = 8'h30 + s[3:0];
            default: hms_at = ":";
        endcase
    endfunction

    // Money, right-aligned: "$12,345.67". pos counts from the right
    // (0 = last cents digit). Leading zeros become spaces.
    function [7:0] money_at(input [39:0] d, input [3:0] pos);
        reg [3:0] left;                  // position of the leftmost digit
        begin
            if      (d[39:36] != 0) left = 4'd12;
            else if (d[35:32] != 0) left = 4'd11;
            else if (d[31:28] != 0) left = 4'd9;
            else if (d[27:24] != 0) left = 4'd8;
            else if (d[23:20] != 0) left = 4'd7;
            else if (d[19:16] != 0) left = 4'd5;
            else if (d[15:12] != 0) left = 4'd4;
            else                    left = 4'd3;  // always show the dollars digit

            if (pos > left + 1)       money_at = SPACE;
            else if (pos == left + 1) money_at = "$";
            else case (pos)
                4'd0:  money_at = 8'h30 + d[3:0];
                4'd1:  money_at = 8'h30 + d[7:4];
                4'd2:  money_at = ".";
                4'd3:  money_at = 8'h30 + d[11:8];
                4'd4:  money_at = 8'h30 + d[15:12];
                4'd5:  money_at = 8'h30 + d[19:16];
                4'd6:  money_at = ",";
                4'd7:  money_at = 8'h30 + d[23:20];
                4'd8:  money_at = 8'h30 + d[27:24];
                4'd9:  money_at = 8'h30 + d[31:28];
                4'd10: money_at = ",";
                4'd11: money_at = 8'h30 + d[35:32];
                default: money_at = 8'h30 + d[39:36];
            endcase
        end
    endfunction

    // ---------- Text that depends on the data ----------
    reg [8*3-1:0]  day_name;
    reg [8*10-1:0] state_name;
    reg [11:0]     state_color;
    reg [8*15-1:0] index_name;

    wire [1:0]  row_index = char_row - 5'd8;  // rows 8-10 -> index 0-2
    wire [39:0] row_bcd   = (row_index == 2'd0) ? p0_bcd :
                            (row_index == 2'd1) ? p1_bcd : p2_bcd;

    always @(*) begin
        case (weekday)
            3'd0:    day_name = "MON";
            3'd1:    day_name = "TUE";
            3'd2:    day_name = "WED";
            3'd3:    day_name = "THU";
            3'd4:    day_name = "FRI";
            3'd5:    day_name = "SAT";
            default: day_name = "SUN";
        endcase

        case (market_state)
            2'd0:    begin state_name = "CLOSED    "; state_color = RED;    end
            2'd1:    begin state_name = "OPENS SOON"; state_color = YELLOW; end
            2'd2:    begin state_name = "OPEN      "; state_color = GREEN;  end
            default: begin state_name = "CLOSING   "; state_color = YELLOW; end
        endcase

        case (row_index)
            2'd0:    index_name = "SPY  S&P 500   ";
            2'd1:    index_name = "QQQ  NASDAQ-100";
            default: index_name = "DIA  DOW JONES ";
        endcase
    end

    wire market_open = (market_state == 2'd2) || (market_state == 2'd3);

    // ---------- Character for each cell ----------
    always @* begin
        char_code  = SPACE;
        char_color = WHITE;
        case (char_row)
            5'd1: begin
                if (char_col < 25) begin
                    char_code  = text_at(TITLE, 25, char_col);
                    char_color = YELLOW;
                end
            end
            5'd3: begin
                if (char_col < 8)
                    char_code = text_at("NEW YORK", 8, char_col);
                else if (char_col >= 10 && char_col < 18)
                    char_code = hms_at(hh_bcd, mm_bcd, ss_bcd, char_col - 10);
                else if (char_col >= 20 && char_col < 23)
                    char_code = text_at(day_name, 3, char_col - 20);
            end
            5'd4: begin
                if (char_col < 7)
                    char_code = text_at("MARKET:", 7, char_col);
                else if (char_col >= 8 && char_col < 18) begin
                    char_code  = text_at(state_name, 10, char_col - 8);
                    char_color = state_color;
                end else if (char_col >= 22 && char_col < 32)
                    char_code = market_open ? text_at("CLOSES IN ", 10, char_col - 22)
                                            : text_at("OPENS IN  ", 10, char_col - 22);
                else if (char_col >= 32 && char_col < 40)
                    char_code = hms_at(cdh_bcd, cdm_bcd, cds_bcd, char_col - 32);
            end
            5'd7: begin
                char_color = CYAN;
                if (char_col >= 2 && char_col < 7)
                    char_code = text_at("INDEX", 5, char_col - 2);
                else if (char_col >= 27 && char_col < 32)
                    char_code = text_at("PRICE", 5, char_col - 27);
            end
            5'd8, 5'd9, 5'd10: begin
                if (char_col >= 2 && char_col < 17)
                    char_code = text_at(index_name, 15, char_col - 2);
                else if (char_col >= 18 && char_col < 32)
                    char_code = money_at(row_bcd, 31 - char_col);
            end
            // TODO: OWNED column, ">" marker, and the portfolio rows 13-19
            default: char_code = SPACE;
        endcase
    end

endmodule
