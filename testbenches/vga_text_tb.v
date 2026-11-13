`timescale 1ns / 1ps

// Testbench for vga_text.
// Checks the character cell math, sync pass-through, and pixel colors.
// Every font row is 8'b1000_0001 here (a stand-in for the real font),
// so only the left and right pixels of each cell are on.
module vga_text_tb(
    );
    reg clk = 0, rst = 1;
    reg pixel_tick = 0, video_on = 1, hsync_in = 1, vsync_in = 1;
    reg [9:0] x = 0, y = 0;
    reg [7:0] char_code = 8'h41;   // 'A'
    reg [11:0] char_color = 12'h0F0;
    wire [6:0] char_col;
    wire [4:0] char_row;
    wire hsync_out, vsync_out;
    wire [11:0] rgb;

    vga_text dut (
        .clk       (clk),
        .rst       (rst),
        .pixel_tick(pixel_tick),
        .video_on  (video_on),
        .hsync_in  (hsync_in),
        .vsync_in  (vsync_in),
        .x         (x),
        .y         (y),
        .char_col  (char_col),
        .char_row  (char_row),
        .char_code (char_code),
        .char_color(char_color),
        .hsync_out (hsync_out),
        .vsync_out (vsync_out),
        .rgb       (rgb)
    );

    integer errors = 0;
    integer k;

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

    // Go to pixel (px, py) like vga_sync does: change x and y, wait, then pixel_tick
    task show_pixel(input [9:0] px, input [9:0] py);
    begin
    x = px; y = py;
    repeat (3) @(posedge clk); #1;
    pixel_tick = 1; @(posedge clk); #1;
    pixel_tick = 0;
    end
    endtask

    initial begin
    $dumpfile("vga_text_tb.vcd");
    $dumpvars(0, vga_text_tb);

    repeat (3) @(posedge clk);
    rst = 0;

    // Stand-in font: left and right pixels on in every row.
    // This runs after time 0, so it replaces the font that font_rom loads.
    for (k = 0; k < 4096; k = k + 1)
        dut.u_font_rom.rom[k] = 8'b1000_0001;

    // 1. Pixel to character cell
    x = 17; y = 35; #1;
    check(char_col, 2, "x 17 -> column 2");
    check(char_row, 2, "y 35 -> row 2");

    // 2. Font bits pick the color
    show_pixel(16, 32);   // left pixel of a cell: on
    check(rgb, 12'h0F0, "font bit 1 -> char_color");
    show_pixel(19, 32);   // middle pixel: off
    check(rgb, 12'h000, "font bit 0 -> background");
    show_pixel(23, 32);   // right pixel: on
    check(rgb, 12'h0F0, "rightmost pixel");

    // 3. Black outside the visible area
    video_on = 0;
    show_pixel(16, 32);
    check(rgb, 12'h000, "black when video_on is 0");

    // 4. hsync is copied through
    hsync_in = 0;
    show_pixel(700, 32);
    check(hsync_out, 0, "hsync passes through");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
