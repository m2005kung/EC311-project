`timescale 1ns / 1ps

// Font ROM: 8 x 16 pixel pictures for ASCII characters 0-255.
// One byte is one row of a character. Bit 7 is the leftmost pixel.
// The output is registered so Vivado can use block RAM.
module font_rom(
    input             clk,
    input      [11:0] addr,   // {char_code[7:0], row[3:0]}
    output reg [7:0]  data    // pixels of that row, one clock after addr
    );

    reg [7:0] rom [0:4095];

    // Font data. src/font_8x16.mem is made by host/make_font.py
    // (edit the drawings there). In Vivado, add font_8x16.mem as a design
    // source next to this file. make sim copies src/*.mem to build/.
    // vga_text_tb writes into rom directly.
    initial begin
        $readmemh("font_8x16.mem", rom);
    end

    // Read one row
    always @(posedge clk)
        data <= rom[addr];

endmodule
