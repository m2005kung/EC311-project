`timescale 1ns / 1ps

// Testbench for chart_view (with chart_history feeding it).
// Sends 40 minutes of SPY, one price each second: $600.00 for the first
// 20 minutes and $601.00 after. Then it runs a prep (y moves into the blank
// rows) for three time ranges and checks pixels, the price labels, and the
// time labels:
//   1D  the whole day (9:30 to 16:00), one column per minute
//   1h  the last 60 minutes, ending at the newest minute
//   1m  the last 60 seconds, from the seconds memory, zoomed in
module chart_view_tb(
    );
    reg clk = 0, rst = 1;
    reg price_update = 0;
    reg [95:0] prices_flat = 0;
    reg [4:0] hh = 9;
    reg [5:0] mm = 30, ss = 0;
    reg [2:0] range = 5;
    reg pixel_tick = 0;
    reg [9:0] x = 0, y = 0;
    wire [10:0] hist_addr;
    wire [31:0] hist_data;
    wire [12:0] sec_addr;
    wire [35:0] sec_data;
    wire meta_has;
    wire [8:0] meta_first, meta_last;
    wire [14:0] meta_first_s, meta_last_s;
    wire [31:0] axis_hi, axis_lo;
    wire has_data;
    wire [84:0] labels;
    wire label_secs;
    wire chart_on;
    wire [11:0] chart_rgb;

    chart_history hist0(clk, rst, price_update, 2'd0, prices_flat, hh, mm, ss, 1'b1,
                        hist_addr, hist_data, sec_addr, sec_data,
                        2'd0, meta_has, meta_first, meta_last, meta_first_s, meta_last_s);

    chart_view view0(clk, rst, 2'd0, range, pixel_tick, x, y,
                     meta_has, meta_first, meta_last, meta_first_s, meta_last_s,
                     hist_addr, hist_data, sec_addr, sec_data,
                     chart_on, chart_rgb, axis_hi, axis_lo, has_data, labels, label_secs);

    integer errors = 0;
    integer s;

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

    // Print the result and stop
    task finish;
    begin
    if (errors == 0)
        $display("ALL TESTS PASSED");
    else
        $display("%0d TEST(S) FAILED", errors);
    $finish;
    end
    endtask

    // One SPY price at session second s
    task send(input integer s, input [31:0] cents);
    begin
    hh = 9 + (30 + s / 60) / 60;
    mm = (30 + s / 60) % 60;
    ss = s % 60;
    @(negedge clk) prices_flat[31:0] = cents; price_update = 1;
    @(negedge clk) price_update = 0;
    end
    endtask

    // Run one prep: go into the blank rows and wait for it to finish
    task prep;
    begin
    @(negedge clk) y = 10'd479;
    repeat (2) @(negedge clk);
    @(negedge clk) y = 10'd480;
    repeat (40000) @(negedge clk);
    end
    endtask

    // Draw one pixel, like the screen does: x and y, then pixel_tick 3 clocks later.
    // The pixel to the left goes first, as in a real scan (the pen is 2 wide).
    task show_pixel(input [9:0] px, input [9:0] py);
    begin
    @(negedge clk) x = px - 1; y = py;
    repeat (2) @(negedge clk);
    pixel_tick = 1;
    @(negedge clk) pixel_tick = 0;
    x = px;
    repeat (2) @(negedge clk);
    pixel_tick = 1;
    @(negedge clk) pixel_tick = 0;
    end
    endtask

    initial begin
    $dumpfile("chart_view_tb.vcd");
    $dumpvars(0, chart_view_tb);
    repeat (3) @(negedge clk);
    rst = 0;

    // 1. 40 minutes, one price a second: $600.00, then $601.00 from minute 20
    for (s = 0; s < 2400; s = s + 1)
        send(s, (s < 1200) ? 60000 : 60100);

    // 2. 1D: range 100 cents, padding 12 above and below
    range = 5; prep;
    check(axis_lo, 59988, "1D bottom price");
    check(axis_hi, 60112, "1D top price");
    show_pixel(80 + 5, 424);
    check(chart_on, 1, "1D: minute 5 at $600.00 (row 424)");
    show_pixel(80 + 30, 224);
    check(chart_on, 1, "1D: minute 30 at $601.00 (row 224)");
    check(chart_rgb, 12'h2C9, "1D: line is green (price went up)");
    check(has_data, 1, "1D: has data");
    show_pixel(80 + 31, 225);
    check(chart_on, 1, "1D: line is 2 pixels thick");
    show_pixel(80 + 20, 324);
    check(chart_on, 1, "1D: step at minute 20");
    show_pixel(80 + 45, 224);
    check(chart_on, 0, "1D: no data after minute 39");
    show_pixel(80 + 5, 300);
    check(chart_on, 0, "1D: empty pixel");
    // Moving average of 16 minutes. Minute 24 is 11 x $600 and 5 x $601
    // ($600.31, row 362), minute 25 is 10 and 6 ($600.37, row 350), so
    // column 25 joins them from row 350 to 362. Minute 30 is $600.68 (row 288).
    show_pixel(80 + 25, 356);
    check(chart_on, 1, "1D: average at minute 25");
    check(chart_rgb, 12'hFD5, "1D: average is amber");
    show_pixel(80 + 25, 349);
    check(chart_on, 0, "1D: average ends at row 350");
    show_pixel(80 + 25, 363);
    check(chart_on, 0, "1D: average ends at row 362");
    show_pixel(80 + 30, 288);
    check(chart_on, 1, "1D: average at minute 30");
    show_pixel(80 + 30, 224);
    check(chart_rgb, 12'h2C9, "1D: price line is drawn over the average");
    show_pixel(80 + 45, 288);
    check(chart_on, 0, "1D: no average after the data");
    check(labels[16:0], {5'd9, 6'd30, 6'd0}, "1D first label 09:30");
    check(labels[84:68], {5'd16, 6'd0, 6'd0}, "1D last label 16:00");
    check(label_secs, 0, "1D labels without seconds");

    // 3. 1h: minutes -20 to 39 across 390 columns (6.5 columns a minute).
    //    Column 100 is before 9:30 (empty), column 200 is minute 10 ($600),
    //    column 300 is minute 26 ($601).
    range = 3; prep;
    show_pixel(80 + 100, 424);
    check(chart_on, 0, "1h: before 9:30 is empty");
    show_pixel(80 + 200, 424);
    check(chart_on, 1, "1h: minute 10 at $600.00");
    show_pixel(80 + 300, 224);
    check(chart_on, 1, "1h: minute 26 at $601.00");
    // The average uses the 15 columns before, not 15 minutes: column 270 is
    // $600.62 (row 300) and column 269 is $600.56 (row 312)
    show_pixel(80 + 270, 306);
    check(chart_on, 1, "1h: average at column 270");
    check(chart_rgb, 12'hFD5, "1h: average is amber");
    show_pixel(80 + 270, 299);
    check(chart_on, 0, "1h: average ends at row 300");
    show_pixel(80 + 270, 313);
    check(chart_on, 0, "1h: average ends at row 312");
    check(labels[16:0], {5'd9, 6'd10, 6'd0}, "1h first label 09:10");
    check(labels[84:68], {5'd10, 6'd10, 6'd0}, "1h last label 10:10");

    // 4. 1m: the last 60 seconds are all $601.00, so the chart zooms in to
    //    the minimum range: 10 cents plus padding ($600.94 to $601.06).
    range = 0; prep;
    check(axis_lo, 60094, "1m bottom price");
    check(axis_hi, 60106, "1m top price");
    show_pixel(80 + 200, 324);
    check(chart_on, 1, "1m: $601.00 in the middle (row 324)");
    check(labels[16:0], {5'd10, 6'd9, 6'd0}, "1m first label 10:09:00");
    check(labels[84:68], {5'd10, 6'd10, 6'd0}, "1m last label 10:10:00");
    check(label_secs, 1, "1m labels with seconds");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
