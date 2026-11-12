`timescale 1ns / 1ps

// Testbench for debounce.
// A bouncy press gives one clean pulse, and short glitches are ignored.
// CLK_FREQ is 1000 and DEBOUNCE_MS is 5, so the input must be steady for 5 clocks.
module debounce_tb(
    );
    reg clk = 0, rst = 1, btn_in = 0;
    wire btn_level, btn_pulse;

    debounce #(.CLK_FREQ(1000), .DEBOUNCE_MS(5)) dut (
        .clk      (clk),
        .rst      (rst),
        .btn_in   (btn_in),
        .btn_level(btn_level),
        .btn_pulse(btn_pulse)
    );

    integer errors = 0;

    // Compare got with expected. For signed values pass $signed(x).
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

    // Count the pulses
    integer pulse_count = 0;
    always @(posedge clk)
        if (btn_pulse) pulse_count = pulse_count + 1;

    initial begin
    $dumpfile("debounce_tb.vcd");
    $dumpvars(0, debounce_tb);

    repeat (3) @(posedge clk);
    rst = 0;

    // 1. A 2-clock glitch is not a press
    btn_in = 1; repeat (2) @(posedge clk);
    btn_in = 0; repeat (20) @(posedge clk);
    check(pulse_count, 0, "glitch ignored");

    // 2. Bounce, then hold
    btn_in = 1; repeat (2) @(posedge clk);
    btn_in = 0; repeat (1) @(posedge clk);
    btn_in = 1; repeat (3) @(posedge clk);
    btn_in = 0; repeat (1) @(posedge clk);
    btn_in = 1; repeat (30) @(posedge clk);
    check(btn_level, 1, "level high while held");
    check(pulse_count, 1, "one pulse for one press");

    // 3. Release
    btn_in = 0; repeat (30) @(posedge clk);
    check(btn_level, 0, "level low after release");
    check(pulse_count, 1, "no pulse on release");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
