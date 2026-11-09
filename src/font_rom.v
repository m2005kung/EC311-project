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

    // TODO: fill the ROM with a font. Two ways:
    //   a. $readmemh("font_8x16.mem", rom); in the initial block. Put the file
    //      in src/ and add it to Vivado as a design source (make sim copies
    //      src/*.mem to build/). Free 8x16 fonts exist (for example, the IBM
    //      VGA font, which is public domain).
    //   b. In the initial block, set rom[] only for the characters the screen
    //      uses (0-9, A-Z, and a few symbols such as $ . : % + - >).
    // Keep the rom array either way: tb_vga_text writes into it.
    integer k;
    initial begin
        for (k = 0; k < 4096; k = k + 1)
            rom[k] = 8'h00;
    end

    always @(posedge clk) begin
        data <= rom[addr];
    end

endmodule
