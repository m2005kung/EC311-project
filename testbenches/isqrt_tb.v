`timescale 1ns / 1ps

// Testbench for isqrt.
// Checks root*root <= value < (root+1)*(root+1) for edge cases and
// 200 random values.
module isqrt_tb(
    );
    reg clk = 0, rst = 1, start = 0;
    reg [63:0] value = 0;
    wire [31:0] root;
    wire done;

    isqrt sq0(clk, rst, start, value, root, done);

    integer errors = 0;
    integer i;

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

    // Start one square root and wait for it. ok = 1 if the root is right.
    reg ok;
    reg [64:0] lo_sq, hi_sq;
    task try(input [63:0] v);
    begin
    @(negedge clk) value = v; start = 1;
    @(negedge clk) start = 0;
    wait (done); @(negedge clk);
    lo_sq = root * root;
    hi_sq = (root + 65'd1) * (root + 65'd1);
    ok = (lo_sq <= v) && (v < hi_sq);
    end
    endtask

    initial begin
    $dumpfile("isqrt_tb.vcd");
    $dumpvars(0, isqrt_tb);
    repeat (3) @(negedge clk);
    rst = 0;

    // 1. Edge cases
    try(0);                       check(root, 0, "sqrt 0");
    try(1);                       check(root, 1, "sqrt 1");
    try(15);                      check(root, 3, "sqrt 15");
    try(16);                      check(root, 4, "sqrt 16");
    try(64'd10_000_000_000);      check(root, 100_000, "sqrt 1e10");
    try(64'hFFFF_FFFF_FFFF_FFFF); check(root, 32'hFFFF_FFFF, "sqrt max");

    // 2. Random values
    for (i = 0; i < 200; i = i + 1) begin
        try({$random, $random} >> (i % 40));
        if (!ok) begin
            errors = errors + 1;
            $display("FAIL random sqrt of %0d gave %0d", value, root);
        end
    end
    check(errors, 0, "200 random roots");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
