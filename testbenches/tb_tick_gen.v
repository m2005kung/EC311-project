`timescale 1ns / 1ps
// tb_tick_gen: checks that tick comes once every CLK_FREQ / TICK_FREQ cycles.

module tb_tick_gen;

    reg  clk = 0;
    reg  rst = 1;
    wire tick;

    always #5 clk = ~clk;

    // Small numbers so the test is fast: one tick every 10 cycles
    tick_gen #(.CLK_FREQ(10), .TICK_FREQ(1)) dut (
        .clk (clk),
        .rst (rst),
        .tick(tick)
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

    integer tick_count = 0;
    always @(posedge clk) if (tick) tick_count = tick_count + 1;

    initial begin
        $dumpfile("tb_tick_gen.vcd");
        $dumpvars(0, tb_tick_gen);

        repeat (3) @(posedge clk);
        rst = 0;
        tick_count = 0;
        repeat (100) @(posedge clk); #1;
        check(tick_count, 10, "10 ticks in 100 cycles");

        finish;
    end

endmodule
