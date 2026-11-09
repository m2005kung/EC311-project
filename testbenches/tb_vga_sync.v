`timescale 1ns / 1ps
// tb_vga_sync: checks the 640x480 timing over one full frame.
// One frame is 800 x 525 pixels x 4 clocks = 1,680,000 cycles, so this test
// takes a few seconds.

module tb_vga_sync;

    reg        clk = 0;
    reg        rst = 1;
    wire       pixel_tick;
    wire       video_on;
    wire       hsync;
    wire       vsync;
    wire [9:0] x;
    wire [9:0] y;

    always #5 clk = ~clk;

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
            end else begin
                $display("pass %0s", name);
            end
        end
    endtask

    task finish;
        begin
            if (errors == 0) $display("ALL TESTS PASSED");
            else             $display("%0d TEST(S) FAILED", errors);
            $finish;
        end
    endtask

    integer pixel_ticks   = 0;
    integer visible_ticks = 0;
    integer hsync_pulses  = 0;
    integer hsync_len     = 0;   // pixels in the last hsync pulse
    integer max_x         = 0;
    integer max_y         = 0;
    reg     hsync_prev    = 1;

    always @(posedge clk) if (!rst && pixel_tick) begin
        pixel_ticks = pixel_ticks + 1;
        if (video_on) visible_ticks = visible_ticks + 1;
        if (!hsync && hsync_prev) begin hsync_pulses = hsync_pulses + 1; hsync_len = 0; end
        if (!hsync) hsync_len = hsync_len + 1;
        hsync_prev = hsync;
        if (x > max_x) max_x = x;
        if (y > max_y) max_y = y;
    end

    initial begin
        $dumpfile("tb_vga_sync.vcd");
        $dumpvars(0, tb_vga_sync);
        #50000 $dumpoff;   // dump only the start; a full frame makes a very big file

        repeat (3) @(posedge clk);
        rst = 0;
        repeat (800 * 525 * 4) @(posedge clk); #1;

        check(pixel_ticks, 800 * 525, "pixels in one frame");
        check(visible_ticks, 640 * 480, "visible pixels");
        check(hsync_pulses, 525, "one hsync for each line");
        check(hsync_len, 96, "hsync pulse is 96 pixels");
        check(max_x, 799, "x goes to 799");
        check(max_y, 524, "y goes to 524");

        finish;
    end

endmodule
