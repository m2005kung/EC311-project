`timescale 1ns / 1ps

module trade_controls_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1;
    reg [15:0] sw = 0;
    wire buy, sell;
    wire [1:0] stock;
    wire [10:0] order_dollars;
    integer buys = 0, sells = 0, errors = 0;

    trade_controls #(.STABLE_CYCLES(4)) dut (clk, rst, sw, buy, sell, stock, order_dollars);

    always @(posedge clk) begin
        if (buy) buys = buys + 1;
        if (sell) sells = sells + 1;
    end

    task check(input condition, input [255:0] label);
        if (condition !== 1'b1) begin
            $display("FAIL %0s", label);
            errors = errors + 1;
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst = 0;
        check(order_dollars == 1, "minimum order_dollars");
        sw[15] = 1;
        @(negedge clk) sw[15] = 0;
        repeat (10) @(negedge clk);
        check(buys == 0, "bounce ignored");
        sw[15] = 1;
        repeat (20) @(negedge clk);
        check(buys == 1, "one pulse while held");
        sw = 16'h0fff;
        repeat (10) @(negedge clk);
        check(stock == 2 && order_dollars == 1024, "DIA alias and maximum order_dollars");
        sw[15] = 1;
        sw[12] = 1;
        repeat (10) @(negedge clk);
        check(buys == 2 && sells == 1, "both edges produce pulses");
        if (errors == 0) $display("ALL TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule
