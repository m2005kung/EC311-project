`timescale 1ns / 1ps
// vga_text: draws an 80 x 30 grid of text on the VGA screen.
// Each character is 8 pixels wide and 16 pixels high.
//
// For each pixel:
//   1. Find the character cell: char_col = x / 8, char_row = y / 16.
//   2. screen_layout (outside this module) gives char_code and char_color
//      for that cell.
//   3. font_rom gives the 8 pixels of row (y % 16) of that character.
//   4. Pick the bit for column (x % 8). Bit 7 is the leftmost pixel.
//   5. If the bit is 1, draw char_color. If not, draw BG_COLOR.
//
// font_rom has a one-clock delay. x and y change only on pixel_tick
// (every 4 clocks), so the font data is ready before the next pixel.
// Register rgb, hsync_out, and vsync_out on pixel_tick so they stay in step.
//
// Inputs:  pixel_tick, video_on, hsync_in, vsync_in, x, y   from vga_sync
//          char_code, char_color                            from screen_layout
// Outputs: char_col, char_row     to screen_layout
//          hsync_out, vsync_out   to the VGA pins
//          rgb                    {r[3:0], g[3:0], b[3:0]} to the VGA pins

module vga_text #(
    parameter [11:0] BG_COLOR = 12'h000
) (
    input  wire        clk,
    input  wire        rst,
    input  wire        pixel_tick,
    input  wire        video_on,
    input  wire        hsync_in,
    input  wire        vsync_in,
    input  wire [9:0]  x,
    input  wire [9:0]  y,
    output wire [6:0]  char_col,
    output wire [4:0]  char_row,
    input  wire [7:0]  char_code,
    input  wire [11:0] char_color,
    output reg         hsync_out,
    output reg         vsync_out,
    output reg  [11:0] rgb
);

    assign char_col = x[9:3];
    assign char_row = y[8:4];

    wire [7:0] font_bits;

    font_rom u_font_rom (
        .clk (clk),
        .addr({char_code, y[3:0]}),
        .data(font_bits)
    );

    // ---------- Pixel color ----------
    // On pixel_tick, set rgb from font_bits[7 - x[2:0]], video_on,
    //   char_color, and BG_COLOR (black when video_on is 0), and copy
    //   hsync_in / vsync_in to hsync_out / vsync_out.
    wire pixel_on = font_bits[3'd7 - x[2:0]];   // bit 7 is the leftmost pixel

    always @(posedge clk) begin
        if (rst) begin
            hsync_out <= 1'b1;
            vsync_out <= 1'b1;
            rgb       <= 12'h000;
        end else if (pixel_tick) begin
            hsync_out <= hsync_in;
            vsync_out <= vsync_in;
            rgb       <= !video_on ? 12'h000 :
                         pixel_on  ? char_color : BG_COLOR;
        end
    end

endmodule
