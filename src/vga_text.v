`timescale 1ns / 1ps

// Draws an 80 x 30 grid of text on the VGA screen.
// Each character is 8 pixels wide and 16 pixels high.
// screen_layout says which character goes in each cell, font_rom gives
// its pixels. Bit 7 of a font row is the leftmost pixel.
// font_rom takes one clock, but x and y only change every 4 clocks, so the
// font data is ready in time. rgb and the syncs update on pixel_tick together.
module vga_text #(
    parameter [11:0] BG_COLOR = 12'h000
    )(
    input             clk,
    input             rst,
    input             pixel_tick,   // from vga_sync
    input             video_on,     // from vga_sync
    input             hsync_in,     // from vga_sync
    input             vsync_in,     // from vga_sync
    input      [9:0]  x,            // from vga_sync
    input      [9:0]  y,            // from vga_sync
    output     [6:0]  char_col,     // to screen_layout
    output     [4:0]  char_row,     // to screen_layout
    input      [7:0]  char_code,    // from screen_layout
    input      [11:0] char_color,   // from screen_layout
    output reg        hsync_out,    // to the VGA pin
    output reg        vsync_out,    // to the VGA pin
    output reg [11:0] rgb           // {r, g, b}, 4 bits each, to the VGA pins
    );

    // Character cell: column is x / 8, row is y / 16
    assign char_col = x[9:3];
    assign char_row = y[8:4];

    // Font row (y % 16) of this character
    wire [7:0] font_bits;

    font_rom u_font_rom (
        .clk (clk),
        .addr({char_code, y[3:0]}),
        .data(font_bits)
    );

    // Pick the bit for column (x % 8). Bit 7 is the leftmost pixel.
    wire pixel_on = font_bits[3'd7 - x[2:0]];

    // Starting values at power-up
    initial hsync_out = 1'b1;
    initial vsync_out = 1'b1;
    initial rgb = 12'h000;

    // Pixel color: char_color if the font bit is 1, BG_COLOR if not,
    // and black outside the visible area. The syncs are copied through.
    always @(posedge clk) begin
        if (rst) begin
            hsync_out <= 1'b1;
            vsync_out <= 1'b1;
            rgb       <= 12'h000;
        end
        else if (pixel_tick) begin
            hsync_out <= hsync_in;
            vsync_out <= vsync_in;
            rgb       <= !video_on ? 12'h000 :
                         pixel_on  ? char_color : BG_COLOR;
        end
    end

endmodule
