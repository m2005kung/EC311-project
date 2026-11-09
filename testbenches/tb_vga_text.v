`timescale 1ns / 1ps
// tb_vga_text: character cell math, sync pass-through, and pixel colors.
// Uses a font row of 8'b1000_0001 for every character: only the left and
// right pixels of each cell are on. (A stand-in for the real font.)

module tb_vga_text;

    reg         clk = 0;
    reg         rst = 1;
    reg         pixel_tick = 0;
    reg         video_on = 1;
    reg         hsync_in = 1;
    reg         vsync_in = 1;
    reg  [9:0]  x = 0;
    reg  [9:0]  y = 0;
    wire [6:0]  char_col;
    wire [4:0]  char_row;
    reg  [7:0]  char_code = 8'h41;   // 'A'
    reg  [11:0] char_color = 12'h0F0;
    wire        hsync_out;
    wire        vsync_out;
    wire [11:0] rgb;

    always #5 clk = ~clk;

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

    // Go to pixel (px, py) the same way vga_sync does: change x/y, wait, then pixel_tick
    task show_pixel(input [9:0] px, input [9:0] py);
        begin
            x = px; y = py;
            repeat (3) @(posedge clk); #1;
            pixel_tick = 1; @(posedge clk); #1;
            pixel_tick = 0;
        end
    endtask

    integer k;
    initial begin
        $dumpfile("tb_vga_text.vcd");
        $dumpvars(0, tb_vga_text);

        repeat (3) @(posedge clk);
        rst = 0;

        // Stand-in font: left and right pixels on in every row.
        // (Written after time 0, so it replaces the font that font_rom loads.)
        for (k = 0; k < 4096; k = k + 1) dut.u_font_rom.rom[k] = 8'b1000_0001;

        x = 17; y = 35; #1;
        check(char_col, 2, "x 17 -> column 2");
        check(char_row, 2, "y 35 -> row 2");

        show_pixel(16, 32);   // left pixel of a cell: on
        check(rgb, 12'h0F0, "font bit 1 -> char_color");
        show_pixel(19, 32);   // middle pixel: off
        check(rgb, 12'h000, "font bit 0 -> background");
        show_pixel(23, 32);   // right pixel: on
        check(rgb, 12'h0F0, "rightmost pixel");

        video_on = 0;
        show_pixel(16, 32);
        check(rgb, 12'h000, "black when video_on is 0");

        hsync_in = 0;
        show_pixel(700, 32);
        check(hsync_out, 0, "hsync passes through");

        finish;
    end

endmodule
