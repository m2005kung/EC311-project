`timescale 1ns / 1ps
// font_rom: 8 x 16 pixel bitmaps for ASCII characters 0-255.
// One output byte is one row of a character; bit 7 is the leftmost pixel.
// The output is registered, so Vivado can use block RAM.
//
// Inputs:  addr = {char_code[7:0], row[3:0]}
// Outputs: data = pixels of that row, one clock after addr

module font_rom (
    input  wire        clk,
    input  wire [11:0] addr,
    output reg  [7:0]  data
);

    reg [7:0] rom [0:4095];

    // ---------- Font data ----------
    // src/font_8x16.mem is made by host/make_font.py (edit the drawings there).
    // In Vivado, add font_8x16.mem as a design source next to this file.
    // make sim copies src/*.mem to build/. tb_vga_text writes into rom directly.
    initial begin
        $readmemh("font_8x16.mem", rom);
    end

    always @(posedge clk) begin
        data <= rom[addr];
    end

endmodule
