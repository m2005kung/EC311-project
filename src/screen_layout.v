`timescale 1ns / 1ps

// Picks the character and color for each cell of the 80 x 30 text screen.
// Combinational logic only. vga_text asks for one cell at a time.
// The chart itself is drawn by chart_view on top of rows 12-27.
//
//   row  1   WALL STREET TRADING CLOCK
//   row  3   NEW YORK  09:31:05  THU
//   row  4   MARKET: OPEN          CLOSES IN 06:28:55
//   row  7     INDEX                    PRICE  OWNED       ACCOUNT
//   row  8   > SPY  S&P 500         $601.23     10       CASH            $94,912.10
//   row  9     QQQ  NASDAQ-100      $533.66      0       BUYING POWER    $94,912.10
//   row 10     DIA  DOW JONES       $430.52      1       TOTAL VALUE    $100,174.44
//   row 11     QTY    10  SELL ALL OFF                   P/L              +$174.44  +0.17%
//   rows 12-27   price labels | chart (columns 10-58) | legend (columns 60-79)
//   row 28             9:30           11:30          13:30          15:30
//
// Column positions:
//   row 3: time in columns 10-17, weekday in 20-22
//   row 4: state in 8-17, "CLOSES IN" / "OPENS IN" in 22-31, countdown in 32-39
//   rows 8-10: ">" in 0, name in 2-16, price in 18-31, owned in 33-38
//   rows 8-11 right: label in 46-57, money in 58-71, P/L percent in 72-79
//   rows 12 and 27: chart top and bottom prices in 0-9
//   legend: rows 13-23, columns 60-79
// screen_layout_tb checks these positions, so change both together.
module screen_layout #(
    parameter NUM_INDEXES = 3
    )(
    input      [6:0]                char_col,           // 0-79
    input      [4:0]                char_row,           // 0-29
    // Clock and market
    input      [4:0]                hh,
    input      [5:0]                mm,
    input      [5:0]                ss,
    input      [2:0]                weekday,
    input      [1:0]                market_state,
    input      [6:0]                cd_hh,
    input      [5:0]                cd_mm,
    input      [5:0]                cd_ss,
    // Prices and portfolio
    input      [32*NUM_INDEXES-1:0] prices_flat,
    input      [16*NUM_INDEXES-1:0] holdings_flat,
    input      [1:0]                sel_index,
    input      [15:0]               qty,
    input                           sell_all,
    input      [31:0]               cash,
    input      [31:0]               total_value,
    input      [31:0]               pnl,                // signed
    input      [15:0]               pnl_pct_bp,         // signed
    // Automatic trading (stretch goal)
    input                           auto_mode,
    input      [1:0]                auto_last_action,   // 0 none, 1 buy, 2 sell
    input                           strat_sel,          // 0 MA cross, 1 Bollinger
    // Chart
    input                           ma_on,
    input                           bands_on,
    input                           candles_on,
    input      [31:0]               axis_hi,            // cents at the chart top
    input      [31:0]               axis_lo,            // cents at the chart bottom
    // To vga_text
    output reg [7:0]                char_code,          // ASCII code for this cell
    output reg [11:0]               char_color          // {r, g, b} for this cell
    );

    localparam [7:0]  SPACE = 8'h20;

    // Colors
    localparam [11:0] WHITE  = 12'hFFF;
    localparam [11:0] GREEN  = 12'h0F0;
    localparam [11:0] RED    = 12'hF00;
    localparam [11:0] YELLOW = 12'hFF0;
    localparam [11:0] CYAN    = 12'h0FF;
    localparam [11:0] MAGENTA = 12'hF0F;

    localparam [8*25-1:0] TITLE = "WALL STREET TRADING CLOCK";

    // Numbers to decimal digits
    wire [7:0] hh_bcd, mm_bcd, ss_bcd, cdh_bcd, cdm_bcd, cds_bcd;

    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_hh (.bin({2'b00, hh}),   .bcd(hh_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_mm (.bin({1'b0, mm}),    .bcd(mm_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_ss (.bin({1'b0, ss}),    .bcd(ss_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_ch (.bin(cd_hh),         .bcd(cdh_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_cm (.bin({1'b0, cd_mm}), .bcd(cdm_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_cs (.bin({1'b0, cd_ss}), .bcd(cds_bcd));

    wire [39:0] p0_bcd, p1_bcd, p2_bcd;   // 10 digits each

    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p0 (.bin(prices_flat[31:0]),  .bcd(p0_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p1 (.bin(prices_flat[63:32]), .bcd(p1_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p2 (.bin(prices_flat[95:64]), .bcd(p2_bcd));

    // Account numbers. pnl and the percent are signed: show the size, and
    // the sign separately.
    wire        pnl_neg = pnl[31];
    wire [31:0] pnl_abs = pnl_neg ? -pnl : pnl;
    wire        pct_neg = pnl_pct_bp[15];
    wire [15:0] pct_abs = pct_neg ? -pnl_pct_bp : pnl_pct_bp;
    wire [39:0] cash_bcd, total_bcd, pnl_bcd, ahi_bcd, alo_bcd;
    wire [19:0] pct_bcd, qty_bcd, own0_bcd, own1_bcd, own2_bcd;

    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_cash  (.bin(cash),        .bcd(cash_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_total (.bin(total_value), .bcd(total_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_pnl   (.bin(pnl_abs),     .bcd(pnl_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_ahi   (.bin(axis_hi),     .bcd(ahi_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_alo   (.bin(axis_lo),     .bcd(alo_bcd));
    bin_to_bcd #(.BIN_W(16), .DIGITS(5))  bcd_pct   (.bin(pct_abs),     .bcd(pct_bcd));
    bin_to_bcd #(.BIN_W(16), .DIGITS(5))  bcd_qty   (.bin(qty),         .bcd(qty_bcd));
    bin_to_bcd #(.BIN_W(16), .DIGITS(5))  bcd_own0  (.bin(holdings_flat[15:0]),  .bcd(own0_bcd));
    bin_to_bcd #(.BIN_W(16), .DIGITS(5))  bcd_own1  (.bin(holdings_flat[31:16]), .bcd(own1_bcd));
    bin_to_bcd #(.BIN_W(16), .DIGITS(5))  bcd_own2  (.bin(holdings_flat[47:32]), .bcd(own2_bcd));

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

    // Money, right-aligned, like "$12,345.67". pos counts from the right
    // (0 = last cents digit). Leading zeros turn into spaces.
    function [7:0] money_at(input [39:0] d, input [3:0] pos);
        reg [3:0] left;   // position of the leftmost digit
        begin
            if      (d[39:36] != 0) left = 4'd12;
            else if (d[35:32] != 0) left = 4'd11;
            else if (d[31:28] != 0) left = 4'd9;
            else if (d[27:24] != 0) left = 4'd8;
            else if (d[23:20] != 0) left = 4'd7;
            else if (d[19:16] != 0) left = 4'd5;
            else if (d[15:12] != 0) left = 4'd4;
            else                    left = 4'd3;   // always show the dollars digit

            if (pos > left + 1)
                money_at = SPACE;
            else if (pos == left + 1)
                money_at = "$";
            else begin
                case (pos)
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
        end
    endfunction

    // Money with a sign in front of the "$", like "-$12.30"
    function [7:0] signed_money_at(input [39:0] d, input neg, input [3:0] pos);
        reg [3:0] left;
        begin
            if      (d[39:36] != 0) left = 4'd12;
            else if (d[35:32] != 0) left = 4'd11;
            else if (d[31:28] != 0) left = 4'd9;
            else if (d[27:24] != 0) left = 4'd8;
            else if (d[23:20] != 0) left = 4'd7;
            else if (d[19:16] != 0) left = 4'd5;
            else if (d[15:12] != 0) left = 4'd4;
            else                    left = 4'd3;
            if (pos == left + 2)
                signed_money_at = neg ? "-" : "+";
            else if (pos > left + 2)
                signed_money_at = SPACE;
            else
                signed_money_at = money_at(d, pos);
        end
    endfunction

    // Whole number, right-aligned, no leading zeros (5 digits)
    function [7:0] count_at(input [19:0] d, input [2:0] pos);
        reg [2:0] left;
        begin
            if      (d[19:16] != 0) left = 3'd4;
            else if (d[15:12] != 0) left = 3'd3;
            else if (d[11:8]  != 0) left = 3'd2;
            else if (d[7:4]   != 0) left = 3'd1;
            else                    left = 3'd0;
            if (pos > left)
                count_at = SPACE;
            else
                count_at = 8'h30 + d[4*pos +: 4];
        end
    endfunction

    // Percent from hundredths of a percent, like "+0.17%" (pos 0 is the "%")
    function [7:0] pct_at(input [19:0] d, input neg, input [3:0] pos);
        reg [3:0] left;
        begin
            if      (d[19:16] != 0) left = 4'd6;
            else if (d[15:12] != 0) left = 4'd5;
            else                    left = 4'd4;   // always show the ones digit
            case (pos)
                4'd0: pct_at = "%";
                4'd1: pct_at = 8'h30 + d[3:0];
                4'd2: pct_at = 8'h30 + d[7:4];
                4'd3: pct_at = ".";
                4'd4: pct_at = 8'h30 + d[11:8];
                4'd5: pct_at = (left >= 5) ? 8'h30 + d[15:12] : (neg ? "-" : "+");
                4'd6: pct_at = (left >= 6) ? 8'h30 + d[19:16] : (left == 5) ? (neg ? "-" : "+") : SPACE;
                4'd7: pct_at = (left == 6) ? (neg ? "-" : "+") : SPACE;
                default: pct_at = SPACE;
            endcase
        end
    endfunction

    // "ON " or "OFF"
    function [8*3-1:0] on_off(input on);
        on_off = on ? "ON " : "OFF";
    endfunction

    // Text that depends on the data
    reg [8*3-1:0]  day_name;
    reg [8*10-1:0] state_name;
    reg [11:0]     state_color;
    reg [8*15-1:0] index_name;

    wire [1:0]  row_index = char_row - 5'd8;   // rows 8-10 are index 0-2
    wire [39:0] row_bcd   = (row_index == 2'd0) ? p0_bcd :
                            (row_index == 2'd1) ? p1_bcd : p2_bcd;
    wire [19:0] own_bcd   = (row_index == 2'd0) ? own0_bcd :
                            (row_index == 2'd1) ? own1_bcd : own2_bcd;
    wire [39:0] acct_bcd  = (char_row == 5'd10) ? total_bcd : cash_bcd;
    reg  [8*12-1:0] acct_name;
    reg  [8*3-1:0]  chart_name;
    reg  [8*4-1:0]  last_name;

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

        case (char_row)
            5'd8:    acct_name = "CASH        ";
            5'd9:    acct_name = "BUYING POWER";
            default: acct_name = "TOTAL VALUE ";
        endcase

        case (sel_index)
            2'd0:    chart_name = "SPY";
            2'd1:    chart_name = "QQQ";
            default: chart_name = "DIA";
        endcase

        case (auto_last_action)
            2'd1:    last_name = "BUY ";
            2'd2:    last_name = "SELL";
            default: last_name = "NONE";
        endcase
    end

    wire market_open = (market_state == 2'd2) || (market_state == 2'd3);

    // Character for each cell. Blank and white unless a row says otherwise.
    always @(*) begin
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
                end
                else if (char_col >= 22 && char_col < 32)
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
                else if (char_col >= 34 && char_col < 39)
                    char_code = text_at("OWNED", 5, char_col - 34);
                else if (char_col >= 46 && char_col < 53)
                    char_code = text_at("ACCOUNT", 7, char_col - 46);
            end
            5'd8, 5'd9, 5'd10: begin
                if (char_col == 0 && row_index == sel_index) begin
                    char_code  = ">";
                    char_color = YELLOW;
                end
                else if (char_col >= 2 && char_col < 17)
                    char_code = text_at(index_name, 15, char_col - 2);
                else if (char_col >= 18 && char_col < 32)
                    char_code = money_at(row_bcd, 31 - char_col);
                else if (char_col >= 33 && char_col < 39)
                    char_code = count_at(own_bcd, 38 - char_col);
                else if (char_col >= 46 && char_col < 58)
                    char_code = text_at(acct_name, 12, char_col - 46);
                else if (char_col >= 58 && char_col < 72)
                    char_code = money_at(acct_bcd, 71 - char_col);
            end
            5'd11: begin
                if (char_col >= 2 && char_col < 5)
                    char_code = text_at("QTY", 3, char_col - 2);
                else if (char_col >= 6 && char_col < 11)
                    char_code = count_at(qty_bcd, 10 - char_col);
                else if (char_col >= 13 && char_col < 21)
                    char_code = text_at("SELL ALL", 8, char_col - 13);
                else if (char_col >= 22 && char_col < 25)
                    char_code = text_at(on_off(sell_all), 3, char_col - 22);
                else if (char_col >= 46 && char_col < 49)
                    char_code = text_at("P/L", 3, char_col - 46);
                else if (char_col >= 58 && char_col < 72) begin
                    char_code  = signed_money_at(pnl_bcd, pnl_neg, 71 - char_col);
                    char_color = pnl_neg ? RED : GREEN;
                end
                else if (char_col >= 72) begin
                    char_code  = pct_at(pct_bcd, pct_neg, 79 - char_col);
                    char_color = pct_neg ? RED : GREEN;
                end
            end
            5'd12: begin
                if (char_col < 10)
                    char_code = money_at(ahi_bcd, 9 - char_col);
            end
            5'd13: begin
                if (char_col >= 60 && char_col < 65) begin
                    char_code  = text_at("CHART", 5, char_col - 60);
                    char_color = CYAN;
                end
                else if (char_col >= 66 && char_col < 69)
                    char_code = text_at(chart_name, 3, char_col - 66);
            end
            5'd15: begin
                if (char_col >= 60 && char_col < 68) begin
                    char_code  = text_at("OVERLAYS", 8, char_col - 60);
                    char_color = CYAN;
                end
            end
            5'd16: begin
                if (char_col >= 60 && char_col < 68) begin
                    char_code  = text_at("SW3 MA16", 8, char_col - 60);
                    char_color = YELLOW;
                end
                else if (char_col >= 76 && char_col < 79)
                    char_code = text_at(on_off(ma_on), 3, char_col - 76);
            end
            5'd17: begin
                if (char_col >= 60 && char_col < 69) begin
                    char_code  = text_at("SW4 BANDS", 9, char_col - 60);
                    char_color = MAGENTA;
                end
                else if (char_col >= 76 && char_col < 79)
                    char_code = text_at(on_off(bands_on), 3, char_col - 76);
            end
            5'd18: begin
                if (char_col >= 60 && char_col < 71) begin
                    char_code  = text_at("SW5 CANDLES", 11, char_col - 60);
                    char_color = GREEN;
                end
                else if (char_col >= 76 && char_col < 79)
                    char_code = text_at(on_off(candles_on), 3, char_col - 76);
            end
            5'd20: begin
                if (char_col >= 60 && char_col < 68) begin
                    char_code  = text_at("STRATEGY", 8, char_col - 60);
                    char_color = CYAN;
                end
            end
            5'd21: begin
                if (char_col >= 60 && char_col < 63)
                    char_code = text_at("SW6", 3, char_col - 60);
                else if (char_col >= 64 && char_col < 73)
                    char_code = strat_sel ? text_at("BOLLINGER", 9, char_col - 64)
                                          : text_at("MA CROSS ", 9, char_col - 64);
            end
            5'd22: begin
                if (char_col >= 60 && char_col < 69)
                    char_code = text_at("SW15 AUTO", 9, char_col - 60);
                else if (char_col >= 76 && char_col < 79)
                    char_code = text_at(on_off(auto_mode), 3, char_col - 76);
            end
            5'd23: begin
                if (char_col >= 60 && char_col < 64)
                    char_code = text_at("LAST", 4, char_col - 60);
                else if (char_col >= 76 && char_col < 80) begin
                    char_code  = text_at(last_name, 4, char_col - 76);
                    char_color = (auto_last_action == 2'd1) ? GREEN :
                                 (auto_last_action == 2'd2) ? RED : WHITE;
                end
            end
            5'd27: begin
                if (char_col < 10)
                    char_code = money_at(alo_bcd, 9 - char_col);
            end
            5'd28: begin
                if (char_col >= 10 && char_col < 14)
                    char_code = text_at("9:30", 4, char_col - 10);
                else if (char_col >= 25 && char_col < 30)
                    char_code = text_at("11:30", 5, char_col - 25);
                else if (char_col >= 40 && char_col < 45)
                    char_code = text_at("13:30", 5, char_col - 40);
                else if (char_col >= 55 && char_col < 60)
                    char_code = text_at("15:30", 5, char_col - 55);
            end
            default: char_code = SPACE;
        endcase
    end

endmodule
