`timescale 1ns / 1ps
// tb_debounce: a bouncy press gives one clean pulse, and short glitches are ignored.

module tb_debounce;

    reg  clk = 0;
    reg  rst = 1;
    reg  btn_in = 0;
    wire btn_level;
    wire btn_pulse;

    always #5 clk = ~clk;

    // CLK_FREQ 1000 and DEBOUNCE_MS 5: the input must be stable for 5 cycles
    debounce #(.CLK_FREQ(1000), .DEBOUNCE_MS(5)) dut (
        .clk      (clk),
        .rst      (rst),
        .btn_in   (btn_in),
        .btn_level(btn_level),
        .btn_pulse(btn_pulse)
    );

    integer errors = 0;

    // Compare got with expected. Signed values: pass $signed(x).
    task check(input [63:0] got, input [63:0] expected, input [8*48-1:0] name);
        begin
            if (got !== expected) begin
                errors = errors + 1;
                $display("FAIL %0s: got %0d, expected %0d", name, $signed(got), $signed(expected));
            end else begin
                $display("pass %0s", name);
            end
        end
    endtask

    task finish;
        begin
            if (errors == 0) $display("ALL TESTS PASSED");
            else             $display("%0d TEST(S) FAILED", errors);
            $finish;
        end
    endtask

    integer pulse_count = 0;
    always @(posedge clk) if (btn_pulse) pulse_count = pulse_count + 1;

    initial begin
        $dumpfile("tb_debounce.vcd");
        $dumpvars(0, tb_debounce);

        repeat (3) @(posedge clk);
        rst = 0;

        // A 2-cycle glitch must not count as a press
        btn_in = 1; repeat (2) @(posedge clk);
        btn_in = 0; repeat (20) @(posedge clk);
        check(pulse_count, 0, "glitch ignored");

        // Bounce, then hold
        btn_in = 1; repeat (2) @(posedge clk);
        btn_in = 0; repeat (1) @(posedge clk);
        btn_in = 1; repeat (3) @(posedge clk);
        btn_in = 0; repeat (1) @(posedge clk);
        btn_in = 1; repeat (30) @(posedge clk);
        check(btn_level, 1, "level high while held");
        check(pulse_count, 1, "one pulse for one press");

        // Release
        btn_in = 0; repeat (30) @(posedge clk);
        check(btn_level, 0, "level low after release");
        check(pulse_count, 1, "no pulse on release");

        finish;
    end

endmodule
