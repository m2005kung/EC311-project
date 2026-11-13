`timescale 1ns / 1ps

// Testbench for font_rom.
// Checks that the font loaded, space is empty, and letters have pixels.
module font_rom_tb(
    );
    reg clk = 0;
    reg [11:0] addr = 0;
    wire [7:0] data;

    font_rom dut (
        .clk (clk),
        .addr(addr),
        .data(data)
    );

    integer errors = 0;
    integer pixels;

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

    // Count the pixels that are on in all 16 rows of a character
    task count_pixels(input [7:0] char_code, output integer total);
    integer row, b;
    begin
    total = 0;
    for (row = 0; row < 16; row = row + 1) begin
        addr = {char_code, row[3:0]};
        @(posedge clk); #1;   // one clock delay
        for (b = 0; b < 8; b = b + 1)
            total = total + data[b];
    end
    end
    endtask

    initial begin
    $dumpfile("font_rom_tb.vcd");
    $dumpvars(0, font_rom_tb);

    // 1. Space has no pixels
    count_pixels(8'h20, pixels); check(pixels, 0, "space is empty");

    // 2. A letter, a digit, and a symbol have pixels
    count_pixels("A", pixels); check(pixels > 10, 1, "'A' has pixels");
    count_pixels("0", pixels); check(pixels > 10, 1, "'0' has pixels");
    count_pixels("$", pixels); check(pixels > 10, 1, "'$' has pixels");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
