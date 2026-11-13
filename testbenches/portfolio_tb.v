`timescale 1ns / 1ps

module portfolio_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, market_open = 1, buy = 0, sell = 0;
    reg [1:0] stock = 0;
    reg [10:0] quantity = 0;
    reg [95:0] prices = {32'd100, 32'd200, 32'd500000};
    reg [2:0] valid = 3'b111;
    wire [63:0] cash;
    wire [95:0] holdings;
    wire [65:0] total;
    wire [2:0] status;
    integer errors = 0;

    portfolio dut (clk, rst, market_open, buy, sell, stock, quantity,
                   prices, valid, cash, holdings, total, status);

    task check(input condition, input [383:0] label);
        if (condition !== 1'b1) begin
            $display("FAIL %0s", label);
            errors = errors + 1;
        end
    endtask

    task order(input do_buy, do_sell, input [1:0] symbol,
               input [10:0] count, input [2:0] expected_status);
        begin
            buy = do_buy;
            sell = do_sell;
            stock = symbol;
            quantity = count;
            @(negedge clk);
            check(status == expected_status, "order status");
            buy = 0;
            sell = 0;
        end
    endtask

    initial begin
        @(negedge clk);
        rst = 0;
        check(cash == 1000000 && holdings == 0 && status == 0, "starting account");
        order(1, 0, 0, 2, 1);
        check(cash == 0 && holdings == 2, "exact cash buy");
        order(1, 0, 0, 1, 3);
        order(0, 1, 1, 1, 4);
        order(0, 1, 0, 3, 4);
        check(cash == 0 && holdings == 2, "rejections leave account intact");
        prices[31:0] = 600000;
        #1 check(total == 1200000 && cash == 0, "mark to market");
        order(0, 1, 0, 1, 1);
        check(cash == 600000 && holdings == 1, "partial sale uses latest price");
        order(1, 0, 1, 3, 1);
        order(1, 0, 2, 4, 1);
        check(holdings == {32'd4, 32'd3, 32'd1}, "independent positions");
        order(0, 1, 0, 1, 1);
        order(0, 1, 1, 3, 1);
        order(0, 1, 2, 4, 1);
        check(holdings == 0 && cash == 1200000, "liquidation");
        market_open = 0;
        order(1, 0, 0, 1, 2);
        market_open = 1;
        valid = 0;
        order(1, 0, 0, 1, 2);
        valid = 7;
        prices[31:0] = 0;
        order(1, 0, 0, 1, 2);
        order(1, 1, 0, 1, 5);
        order(1, 0, 3, 1, 5);
        order(1, 0, 0, 0, 5);

        // Seed boundary states to exercise overflow without millions of orders.
        dut.shares[0] = 32'hffffffff;
        prices[31:0] = 32'hffffffff;
        dut.cash_cents = 64'hffffffffffffffff;
        #1 check(total == 66'h1fffffffe00000000, "total exceeds 64 bits");
        order(1, 0, 0, 1, 5);
        order(0, 1, 0, 1, 5);
        check(cash == 64'hffffffffffffffff && holdings[31:0] == 32'hffffffff,
              "overflow leaves account intact");
        rst = 1;
        @(negedge clk);
        check(cash == 1000000 && holdings == 0 && status == 0, "reset clears account");
        if (errors == 0) $display("ALL TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule
