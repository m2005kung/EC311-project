`timescale 1ns / 1ps

// Testbench for screen_layout.
// Reads characters back from the screen and checks the text.
// Update the expected text when the team changes the layout.
module screen_layout_tb(
    );
    reg [6:0] char_col = 0;
    reg [4:0] char_row = 0;

    // Clock and market
    reg [4:0] hh = 9;
    reg [5:0] mm = 31;
    reg [5:0] ss = 5;
    reg [2:0] weekday = 0;
    reg [1:0] market_state = 2;   // OPEN
    reg [6:0] cd_hh = 6;
    reg [5:0] cd_mm = 28;
    reg [5:0] cd_ss = 55;

    // Prices and the chart
    reg [95:0] prices_flat = {32'd4_521_000, 32'd2_010_150, 32'd601_234};
    reg [1:0] sel_index = 0;
    reg [31:0] axis_hi = 60_412, axis_lo = 59_900;

    wire [7:0] char_code;
    wire [11:0] char_color;

    screen_layout dut (
        .char_col        (char_col),
        .char_row        (char_row),
        .hh              (hh),
        .mm              (mm),
        .ss              (ss),
        .weekday         (weekday),
        .market_state    (market_state),
        .cd_hh           (cd_hh),
        .cd_mm           (cd_mm),
        .cd_ss           (cd_ss),
        .prices_flat     (prices_flat),
        .sel_index       (sel_index),
        .axis_hi         (axis_hi),
        .axis_lo         (axis_lo),
        .char_code       (char_code),
        .char_color      (char_color)
    );

    integer errors = 0;
    reg [8*40-1:0] line;   // text read by read_text

    // Compare got with expected. Signed values: pass $signed(x).
    task check(input [63:0] got, input [63:0] expected, input [8*48-1:0] name);
    begin
    if (got !== expected) begin
        errors = errors + 1;
        $display("FAIL %0s: got %0d, expected %0d", name, $signed(got), $signed(expected));
    end
    else
        $display("pass %0s", name);
    end
    endtask

    task finish;
    begin
    if (errors == 0)
        $display("ALL TESTS PASSED");
    else
        $display("%0d TEST(S) FAILED", errors);
    $finish;
    end
    endtask

    // Read n characters of one row, starting at column col
    task read_text(input [4:0] row, input [6:0] col, input integer n);
    integer i;
    begin
    line = 0;
    for (i = 0; i < n; i = i + 1) begin
        char_row = row; char_col = col + i; #1;
        line = {line[8*39-1:0], char_code};
    end
    $display("row %0d, col %0d: \"%0s\"", row, col, line);
    end
    endtask

    initial begin
    $dumpfile("screen_layout_tb.vcd");
    $dumpvars(0, screen_layout_tb);

    // Text positions follow the layout in src/screen_layout.v

    // 1. Title and clock
    read_text(1, 0, 25);
    check(line[8*25-1:0] == "WALL STREET TRADING CLOCK", 1, "title");
    read_text(3, 10, 8);
    check(line[8*8-1:0] == "09:31:05", 1, "clock time");

    // 2. Empty cell
    char_row = 29; char_col = 79; #1;
    check(char_code, 8'h20, "bottom-right cell is a space");

    // 3. Weekday and market row
    read_text(3, 20, 3);
    check(line[8*3-1:0] == "MON", 1, "weekday");
    read_text(4, 0, 40);
    check(line[8*40-1:0] == "MARKET: OPEN          CLOSES IN 06:28:55", 1, "market row");

    // 4. Prices, right-aligned in columns 18-31
    read_text(8, 18, 14);
    check(line[8*14-1:0] == "     $6,012.34", 1, "price 0");
    read_text(9, 18, 14);
    check(line[8*14-1:0] == "    $20,101.50", 1, "price 1");
    read_text(10, 2, 30);
    check(line[8*30-1:0] == "DIA  DOW JONES      $45,210.00", 1, "index 2 row");

    // 5. Closed market: the label changes, a small price keeps one dollars digit
    market_state = 0; prices_flat[31:0] = 32'd5;
    read_text(4, 8, 32);
    check(line[8*32-1:0] == "CLOSED        OPENS IN  06:28:55", 1, "closed row");
    read_text(8, 18, 14);
    check(line[8*14-1:0] == "         $0.05", 1, "price under $1");

    // 6. Marker on the charted index
    read_text(8, 0, 1);
    check(line[7:0] == ">", 1, "marker on SPY");
    read_text(9, 0, 1);
    check(line[7:0] == " ", 1, "no marker on QQQ");
    sel_index = 2;
    read_text(10, 0, 1);
    check(line[7:0] == ">", 1, "marker moves to DIA");
    read_text(13, 60, 9);
    check(line[8*9-1:0] == "CHART DIA", 1, "chart name");

    // 7. Chart labels
    read_text(12, 0, 10);
    check(line[8*10-1:0] == "   $604.12", 1, "chart top price");
    read_text(27, 0, 10);
    check(line[8*10-1:0] == "   $599.00", 1, "chart bottom price");
    read_text(28, 10, 4);
    check(line[8*4-1:0] == "9:30", 1, "time label");

    finish;
    end
endmodule
