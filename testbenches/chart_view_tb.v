`timescale 1ns / 1ps

// Testbench for chart_view (with chart_history feeding it).
// Sends 20 minutes of SPY at $600.00 and 20 minutes at $601.00, runs one
// prep (y moves into the blank rows), then checks pixels: the price line,
// the border, an empty pixel, the price labels, and candle mode.
module chart_view_tb(
    );
    reg clk = 0, rst = 1;
    reg price_update = 0;
    reg [95:0] prices_flat = 0;
    reg [4:0] hh = 9;
    reg [5:0] mm = 30;
    reg pixel_tick = 0;
    reg [9:0] x = 0, y = 0;
    reg ma_on = 0, bands_on = 0, candles_on = 0;
    wire [10:0] hist_addr;
    wire [128:0] hist_data;
    wire [8:0] cdl_addr;
    wire [127:0] cdl_data;
    wire meta_has;
    wire [8:0] meta_first, meta_last;
    wire [31:0] meta_min, meta_max, axis_hi, axis_lo;
    wire chart_on;
    wire [11:0] chart_rgb;

    chart_history hist0(clk, rst, price_update, 2'd0, prices_flat, hh, mm, 1'b1,
                        hist_addr, hist_data, cdl_addr, cdl_data,
                        2'd0, meta_has, meta_first, meta_last, meta_min, meta_max);

    chart_view view0(clk, rst, 2'd0, ma_on, bands_on, candles_on, pixel_tick, x, y,
                     meta_has, meta_first, meta_last, meta_min, meta_max,
                     hist_addr, hist_data, cdl_addr, cdl_data,
                     chart_on, chart_rgb, axis_hi, axis_lo);

    integer errors = 0;
    integer t;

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

    // One SPY price at session minute t
    task send(input integer t, input [31:0] cents);
    begin
    hh = 9 + (30 + t) / 60;
    mm = (30 + t) % 60;
    @(negedge clk) prices_flat[31:0] = cents; price_update = 1;
    @(negedge clk) price_update = 0;
    repeat (150) @(negedge clk);
    end
    endtask

    // Run one prep: go into the blank rows and wait for it to finish
    task prep;
    begin
    @(negedge clk) y = 10'd479;
    repeat (2) @(negedge clk);
    @(negedge clk) y = 10'd480;
    repeat (5000) @(negedge clk);
    end
    endtask

    // Draw one pixel, like vga_text does: x and y, then pixel_tick 3 clocks later
    task show_pixel(input [9:0] px, input [9:0] py);
    begin
    @(negedge clk) x = px; y = py;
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

    // 1. 20 minutes at $600.00, then 20 minutes at $601.00
    for (t = 0; t < 40; t = t + 1)
        send(t, (t < 20) ? 60000 : 60100);
    prep;

    // 2. Price labels: range 100 cents, padding 12 above and below
    check(axis_lo, 59988, "bottom price");
    check(axis_hi, 60112, "top price");

    // 3. The price line at minute 5 is on row 424 ($600.00), white
    show_pixel(80 + 5, 424);
    check(chart_on, 1, "price line on");
    check(chart_rgb, 12'hFFF, "price line white");

    // 4. Nothing at minute 5 on row 300
    show_pixel(80 + 5, 300);
    check(chart_on, 0, "empty pixel");

    // 5. The left border
    show_pixel(80, 300);
    check(chart_on, 1, "border on");
    check(chart_rgb, 12'h666, "border gray");

    // 6. Outside the chart
    show_pixel(10, 300);
    check(chart_on, 0, "left of the chart");

    // 7. Candle mode: candle 1 (minutes 5-9), middle column 7, row 424, green
    candles_on = 1;
    show_pixel(80 + 7, 424);
    check(chart_on, 1, "candle on");
    check(chart_rgb, 12'h0F0, "candle green");

    // 8. Minute 30: price $601.00 on row 224. MA16 is $600.68 (5 minutes
    //    at $600, 11 at $601), on row 288, yellow when SW3 is on.
    candles_on = 0;
    show_pixel(80 + 30, 224);
    check(chart_rgb, 12'hFFF, "price at minute 30");
    show_pixel(80 + 30, 288);
    check(chart_on, 0, "MA off");
    ma_on = 1;
    show_pixel(80 + 30, 288);
    check(chart_on, 1, "MA on");
    check(chart_rgb, 12'hFF0, "MA yellow");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
