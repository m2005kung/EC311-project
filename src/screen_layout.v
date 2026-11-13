`timescale 1ns / 1ps

// Picks the character and color for each cell of the 80 x 30 text screen.
// Combinational logic only. vga_text asks for one cell at a time.
// The chart itself is drawn by chart_view on top of rows 12-27.
//
//   row  1   WALL STREET TRADING CLOCK
//   row  3   NEW YORK  09:31:05  THU
//   row  4   MARKET: OPEN          CLOSES IN 06:28:55
//   row  7     INDEX                    PRICE
//   row  8   > SPY  S&P 500         $601.23
//   row  9     QQQ  NASDAQ-100      $533.66
//   row 10     DIA  DOW JONES       $430.52
//   rows 12-27   price labels | chart (columns 10-58) | CHART SPY (columns 60-79)
//   row 28             9:30           11:30          13:30          15:30
//
// Column positions:
//   row 3: time in columns 10-17, weekday in 20-22
//   row 4: state in 8-17, "CLOSES IN" / "OPENS IN" in 22-31, countdown in 32-39
//   rows 8-10: ">" (the charted index) in 0, name in 2-16, price in 18-31
//   rows 12 and 27: chart top and bottom prices in 0-9
//   rows 13-14: chart name and how to switch it (keys 1 2 3 or SW1-0), columns 60-79
// screen_layout_tb checks these positions, so change both together.
module screen_layout(
    input      [6:0]  char_col,       // 0-79
    input      [4:0]  char_row,       // 0-29
    // Clock and market
    input      [4:0]  hh,
    input      [5:0]  mm,
    input      [5:0]  ss,
    input      [2:0]  weekday,
    input      [1:0]  market_state,
    input      [6:0]  cd_hh,
    input      [5:0]  cd_mm,
    input      [5:0]  cd_ss,
    // Prices and the chart
    input      [95:0] prices_flat,    // [32*i +: 32] = price of index i
    input      [1:0]  sel_index,      // index on the chart
    input      [31:0] axis_hi,        // cents at the chart top
    input      [31:0] axis_lo,        // cents at the chart bottom
    input      [63:0] cash_cents,
    input      [65:0] total_cents,
    input      [95:0] holdings_flat,
    input      [10:0] trade_quantity,
    input      [2:0] trade_status,
    // To vga_text
    output reg [7:0]  char_code,      // ASCII code for this cell
    output reg [11:0] char_color      // {r, g, b} for this cell
    );

    localparam [7:0]  SPACE = 8'h20;

    // Colors
    localparam [11:0] WHITE  = 12'hFFF;
    localparam [11:0] GREEN  = 12'h0F0;
    localparam [11:0] RED    = 12'hF00;
    localparam [11:0] YELLOW = 12'hFF0;
    localparam [11:0] CYAN   = 12'h0FF;

    localparam [8*25-1:0] TITLE = "WALL STREET TRADING CLOCK";

    // Numbers to decimal digits
    wire [7:0] hh_bcd, mm_bcd, ss_bcd, cdh_bcd, cdm_bcd, cds_bcd;

    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_hh (.bin({2'b00, hh}),   .bcd(hh_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_mm (.bin({1'b0, mm}),    .bcd(mm_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_ss (.bin({1'b0, ss}),    .bcd(ss_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_ch (.bin(cd_hh),         .bcd(cdh_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_cm (.bin({1'b0, cd_mm}), .bcd(cdm_bcd));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) bcd_cs (.bin({1'b0, cd_ss}), .bcd(cds_bcd));

    wire [39:0] p0_bcd, p1_bcd, p2_bcd, ahi_bcd, alo_bcd;   // 10 digits each

    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p0  (.bin(prices_flat[31:0]),  .bcd(p0_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p1  (.bin(prices_flat[63:32]), .bcd(p1_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_p2  (.bin(prices_flat[95:64]), .bcd(p2_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_ahi (.bin(axis_hi),            .bcd(ahi_bcd));
    bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_alo (.bin(axis_lo),            .bcd(alo_bcd));

    wire [79:0] cash_bcd, total_bcd;
    wire [119:0] shares_bcd;
    wire [15:0] quantity_bcd;

    bin_to_bcd #(.BIN_W(64), .DIGITS(20)) bcd_cash (.bin(cash_cents), .bcd(cash_bcd));
    bin_to_bcd #(.BIN_W(66), .DIGITS(20)) bcd_total (.bin(total_cents), .bcd(total_bcd));
    bin_to_bcd #(.BIN_W(11), .DIGITS(4)) bcd_quantity (.bin(trade_quantity), .bcd(quantity_bcd));

    genvar stock;
    generate
        for (stock = 0; stock < 3; stock = stock + 1) begin : share_digits
            bin_to_bcd #(.BIN_W(32), .DIGITS(10)) bcd_shares (
                .bin(holdings_flat[32*stock +: 32]), .bcd(shares_bcd[40*stock +: 40])
            );
        end
    endgenerate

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

    // Text that depends on the data
    reg [8*3-1:0]  day_name;
    reg [8*10-1:0] state_name;
    reg [11:0]     state_color;
    reg [8*15-1:0] index_name;
    reg [8*3-1:0]  chart_name;

    wire [1:0]  row_index = char_row - 5'd8;   // rows 8-10 are index 0-2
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

        case (sel_index)
            2'd0:    chart_name = "SPY";
            2'd1:    chart_name = "QQQ";
            default: chart_name = "DIA";
        endcase
    end

    wire market_open = (market_state == 2'd2) || (market_state == 2'd3);

    // Format a right-aligned 22-column dollar amount with two decimal digits.
    function [7:0] account_at(input [79:0] digits, input [4:0] position);
        integer i;
        integer dollar_position;
        begin
            dollar_position = 17;
            for (i = 3; i < 20; i = i + 1)
                if (digits[4*i +: 4] != 0)
                    dollar_position = 19 - i;

            if (position < dollar_position)
                account_at = SPACE;
            else if (position == dollar_position)
                account_at = "$";
            else if (position < 19)
                account_at = "0" + digits[4*(20-position) +: 4];
            else if (position == 19)
                account_at = ".";
            else
                account_at = "0" + digits[4*(21-position) +: 4];
        end
    endfunction

    reg [8*24-1:0] order_message;
    always @* begin
        case (trade_status)
            3'd0: order_message = "READY                   ";
            3'd1: order_message = "ORDER FILLED            ";
            3'd2: order_message = "CLOSED / WAIT FOR QUOTE ";
            3'd3: order_message = "INSUFFICIENT CASH       ";
            3'd4: order_message = "INSUFFICIENT SHARES     ";
            default: order_message = "INVALID ORDER           ";
        endcase
    end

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
            5'd5: begin
                if (char_col < 12)
                    char_code = text_at("BUYING POWER", 12, char_col);
                else if (char_col >= 13 && char_col < 35) begin
                    char_code = account_at(cash_bcd, char_col - 13);
                    char_color = GREEN;
                end else if (char_col >= 39 && char_col < 50)
                    char_code = text_at("TOTAL VALUE", 11, char_col - 39);
                else if (char_col >= 51 && char_col < 73) begin
                    char_code = account_at(total_bcd, char_col - 51);
                    char_color = GREEN;
                end
            end
            5'd6: begin
                if (char_col < 24) begin
                    char_code = text_at(order_message, 24, char_col);
                    char_color = (trade_status <= 1) ? CYAN : RED;
                end
            end
            5'd7: begin
                char_color = CYAN;
                if (char_col >= 2 && char_col < 7)
                    char_code = text_at("INDEX", 5, char_col - 2);
                else if (char_col >= 27 && char_col < 32)
                    char_code = text_at("PRICE", 5, char_col - 27);
                else if (char_col >= 36 && char_col < 42)
                    char_code = text_at("SHARES", 6, char_col - 36);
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
                else if (char_col >= 36 && char_col < 46)
                    char_code = "0" + shares_bcd[40*row_index + 4*(45-char_col) +: 4];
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
            5'd14: begin
                if (char_col >= 60 && char_col < 76)
                    char_code = text_at("KEYS 1 2 3 OR SW", 16, char_col - 60);
            end
            5'd16:
                if (char_col >= 60 && char_col < 68)
                    char_code = text_at("SW15 BUY", 8, char_col - 60);
            5'd17:
                if (char_col >= 60 && char_col < 69)
                    char_code = text_at("SW12 SELL", 9, char_col - 60);
            5'd19:
                if (char_col >= 60 && char_col < 73)
                    char_code = text_at("QTY SW11-2 +1", 13, char_col - 60);
            5'd20: begin
                if (char_col >= 60 && char_col < 64)
                    char_code = "0" + quantity_bcd[4*(63-char_col) +: 4];
                else if (char_col >= 65 && char_col < 71)
                    char_code = text_at("SHARES", 6, char_col - 65);
            end
            5'd22:
                if (char_col >= 60 && char_col < 73)
                    char_code = text_at("LOW THEN HIGH", 13, char_col - 60);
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
