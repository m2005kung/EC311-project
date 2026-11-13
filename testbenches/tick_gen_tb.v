`timescale 1ns / 1ps

// Testbench for tick_gen.
// Checks that tick comes once every CLK_FREQ / TICK_FREQ clocks.
// Small numbers so the test is fast: one tick every 10 clocks.
module tick_gen_tb(
    );
    reg clk = 0, rst = 1;
    wire tick;

    tick_gen #(10, 1) tg0(clk, rst, tick);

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

    // Count the ticks
    integer tick_count = 0;
    always @(posedge clk) if (tick) tick_count = tick_count + 1;

    initial begin
    $dumpfile("tick_gen_tb.vcd");
    $dumpvars(0, tick_gen_tb);

    // 1. After reset, 100 clocks give 10 ticks
    repeat (3) @(posedge clk);
    rst = 0;
    tick_count = 0;
    repeat (100) @(posedge clk); #1;
    check(tick_count, 10, "10 ticks in 100 cycles");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
