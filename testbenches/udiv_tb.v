`timescale 1ns / 1ps

// Testbench for udiv.
// Checks edge cases and 200 random divisions against the / operator.
module udiv_tb(
    );
    reg clk = 0, rst = 1, start = 0;
    reg [31:0] num = 0, den = 1;
    wire [31:0] quotient;
    wire done;

    udiv dv0(clk, rst, start, num, den, quotient, done);

    integer errors = 0;
    integer i, bad = 0;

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

    // Start one division and wait for it
    task divide(input [31:0] a, input [31:0] b);
    begin
    @(negedge clk) num = a; den = b; start = 1;
    @(negedge clk) start = 0;
    wait (done); @(negedge clk);
    end
    endtask

    initial begin
    $dumpfile("udiv_tb.vcd");
    $dumpvars(0, udiv_tb);
    repeat (3) @(negedge clk);
    rst = 0;

    // 1. Edge cases
    divide(0, 7);                    check(quotient, 0, "0 / 7");
    divide(7, 7);                    check(quotient, 1, "7 / 7");
    divide(247 << 16, 455);          check(quotient, (247 << 16) / 455, "chart scale");
    divide(32'hFFFF_FFFF, 1);        check(quotient, 32'hFFFF_FFFF, "max / 1");
    divide(5, 0);                    check(quotient, 32'hFFFF_FFFF, "divide by 0");

    // 2. Random divisions
    for (i = 0; i < 200; i = i + 1) begin
        divide($random, ($random >> (i % 31)) | 1);
        if (quotient !== num / den) bad = bad + 1;
    end
    check(bad, 0, "200 random divisions");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
