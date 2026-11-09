`timescale 1ns / 1ps
// screen_layout: decides which character goes in each cell of the 80 x 30
// text screen, and its color. Combinational logic only.
// vga_text asks for one cell (char_col, char_row) at a time.
//
// Suggested layout (change it as the team likes):
//
//   row  1   WALL STREET TRADING CLOCK
//   row  3   NEW YORK  09:31:05  MON
//   row  4   MARKET: OPEN          CLOSES IN 06:28:55
//   row  7     INDEX       PRICE         OWNED
//   row  8   > S&P 500     $6,012.34     10
//   row  9     NASDAQ      $20,101.50    0
//   row 10     DOW JONES   $45,210.00    1
//   row 13   CASH          $94,912.10
//   row 14   VALUE         $100,174.44
//   row 15   P/L           +$174.44   +0.17%
//   row 18   QTY: 10       SELL ALL: OFF
//   row 19   AUTO: ON      LAST: BUY
//
// Text starts at column 0. On row 3, the time is in columns 10-17.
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

    // TODO: fill in the layout.
    always @* begin
        char_code  = SPACE;
        char_color = WHITE;
        case (char_row)
            // TODO: one case for each row that has text
            default: char_code = SPACE;
        endcase
    end

endmodule
