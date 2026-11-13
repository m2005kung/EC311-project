`timescale 1ns / 1ps

// Testbench for bin_to_bcd.
// Converts some numbers and checks the BCD digits.
// Uses a 32-bit, 10 digit one and a 7-bit, 2 digit one.
module bin_to_bcd_tb(
    );
    reg [31:0] bin32;
    reg [6:0] bin7;
    wire [39:0] bcd32;
    wire [7:0] bcd7;

    bin_to_bcd #(32, 10) conv32(bin32, bcd32);
    bin_to_bcd #(7, 2)   conv7(bin7, bcd7);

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

    // Print the result and stop
    task finish;
    begin
    if (errors == 0)
        $display("ALL TESTS PASSED");
    else
        $display("%0d TEST(S) FAILED", errors);
    $finish;
    end
    endtask

    initial begin
    $dumpfile("bin_to_bcd_tb.vcd");
    $dumpvars(0, bin_to_bcd_tb);

    // 1. 32-bit numbers, up to the max
    bin32 = 0;            #1; check(bcd32, 40'h00_0000_0000, "0");
    bin32 = 9;            #1; check(bcd32, 40'h00_0000_0009, "9");
    bin32 = 10;           #1; check(bcd32, 40'h00_0000_0010, "10");
    bin32 = 600_000;      #1; check(bcd32, 40'h00_0060_0000, "600000");
    bin32 = 1234567890;   #1; check(bcd32, 40'h12_3456_7890, "1234567890");
    bin32 = 32'hFFFFFFFF; #1; check(bcd32, 40'h42_9496_7295, "4294967295 (max)");

    // 2. 7-bit numbers
    bin7 = 0;  #1; check(bcd7, 8'h00, "7-bit 0");
    bin7 = 59; #1; check(bcd7, 8'h59, "7-bit 59");
    bin7 = 99; #1; check(bcd7, 8'h99, "7-bit 99");

    finish;
    end
endmodule
