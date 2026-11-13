`timescale 1ns / 1ps

// Testbench for vga_sync.
// Checks the 640x480 timing over one full frame.
// One frame is 800 x 525 pixels x 4 clocks = 1,680,000 clocks, so it takes a while.
module vga_sync_tb(
    );
    reg clk = 0, rst = 1;
    wire pixel_tick, video_on, hsync, vsync;
    wire [9:0] x, y;

    vga_sync dut (
        .clk       (clk),
        .rst       (rst),
        .pixel_tick(pixel_tick),
        .video_on  (video_on),
        .hsync     (hsync),
        .vsync     (vsync),
        .x         (x),
        .y         (y)
    );

    integer errors = 0;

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

    // Count what happens on each pixel
    integer pixel_ticks = 0, visible_ticks = 0, hsync_pulses = 0;
    integer hsync_len = 0;   // pixels in the last hsync pulse
    integer max_x = 0, max_y = 0;
    reg hsync_prev = 1;

    always @(posedge clk) begin
        if (!rst && pixel_tick) begin
            pixel_ticks = pixel_ticks + 1;
            if (video_on)
                visible_ticks = visible_ticks + 1;
            if (!hsync && hsync_prev) begin
                hsync_pulses = hsync_pulses + 1;
                hsync_len = 0;
            end
            if (!hsync)
                hsync_len = hsync_len + 1;
            hsync_prev = hsync;
            if (x > max_x)
                max_x = x;
            if (y > max_y)
                max_y = y;
        end
    end

    initial begin
    $dumpfile("vga_sync_tb.vcd");
    $dumpvars(0, vga_sync_tb);
    #50000 $dumpoff;   // only dump the start, a full frame makes a huge file

    // 1. Reset, then run one full frame
    repeat (3) @(posedge clk);
    rst = 0;
    repeat (800 * 525 * 4) @(posedge clk); #1;

    // 2. Pixel counts
    check(pixel_ticks, 800 * 525, "pixels in one frame");
    check(visible_ticks, 640 * 480, "visible pixels");

    // 3. hsync pulses
    check(hsync_pulses, 525, "one hsync for each line");
    check(hsync_len, 96, "hsync pulse is 96 pixels");

    // 4. x and y ranges
    check(max_x, 799, "x goes to 799");
    check(max_y, 524, "y goes to 524");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
