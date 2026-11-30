`timescale 1ns / 1ps

module portfolio_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1, market_open = 1, buy = 0, sell = 0;
    reg [1:0] stock = 0;
    reg [13:0] order_dollars = 0;
    reg [95:0] prices = {32'd100, 32'd200, 32'd600000};
    reg [2:0] valid = 3'b111;
    wire [63:0] cash;
    wire [191:0] holdings, position_values;
    wire [65:0] total;
    wire [2:0] status;
    integer errors = 0;

    portfolio dut (clk, rst, market_open, buy, sell, stock, order_dollars,
                   prices, valid, cash, holdings, position_values, total, status);

    task check(input condition, input [383:0] label);
        if (condition !== 1'b1) begin
            $display("FAIL %0s", label);
            errors = errors + 1;
        end
    endtask

    task order(input do_buy, do_sell, input [1:0] symbol,
               input [13:0] dollars, input [2:0] expected_status);
        begin
            buy = do_buy;
            sell = do_sell;
            stock = symbol;
            order_dollars = dollars;
            @(negedge clk);
            buy = 0;
            sell = 0;
            repeat (55) @(negedge clk);
            check(status == expected_status, "order status");
        end
    endtask

    initial begin
        @(negedge clk);
        rst = 0;
        check(cash == 1000000 && holdings == 0 && status == 0, "starting account");
        order(1, 0, 0, 300, 1);
        check(cash == 970000 && holdings == 214748365, "$300 fractional buy");
        order(0, 1, 1, 1, 4);
        order(0, 1, 0, 301, 4);
        check(cash == 970000 && holdings == 214748365, "rejections leave account intact");
        prices[31:0] = 650000;
        #1 check(total == 1002500 && position_values[63:0] == 32500, "mark to market");
        order(0, 1, 0, 300, 1);
        check(cash == 1000000 && position_values[63:0] == 2500, "partial sale uses latest price");
        order(1, 0, 1, 3, 1);
        order(1, 0, 2, 4, 1);
        check(position_values == {64'd400, 64'd300, 64'd2500}, "independent positions");
        order(0, 1, 0, 25, 1);
        order(0, 1, 1, 3, 1);
        order(0, 1, 2, 4, 1);
        check(holdings == 0 && cash == 1002500, "liquidation");
        dut.cash_cents = 30000;
        order(1, 0, 0, 301, 3);
        order(1, 0, 0, 300, 1);
        check(cash == 0 && position_values[63:0] == 30000, "exact cash buy");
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
        dut.shares[0] = 64'hffffffffffffffff;
        prices[31:0] = 32'hffffffff;
        dut.cash_cents = 64'hffffffffffffffff;
        #1 check(total == 66'h1fffffffefffffffe, "total exceeds 64 bits");
        order(1, 0, 0, 1, 5);
        order(0, 1, 0, 1, 5);
        check(cash == 64'hffffffffffffffff && holdings[63:0] == 64'hffffffffffffffff,
              "overflow leaves account intact");
        rst = 1;
        @(negedge clk);
        check(cash == 1000000 && holdings == 0 && status == 0, "reset clears account");

        // A price change in the middle of a sell: the order keeps its own price.
        // Sell $50 of $100 at $100.00, and the price drops to $50.00 meanwhile.
        rst = 0;
        prices[31:0] = 10000;
        order(1, 0, 0, 100, 1);
        sell = 1;
        order_dollars = 50;
        @(negedge clk);
        sell = 0;
        repeat (5) @(negedge clk);
        prices[31:0] = 5000;
        repeat (50) @(negedge clk);
        check(status == 1 && cash == 995000 && holdings[63:0] == 64'h80000000,
              "price drop during a sell");
        // $75 is more than the position is worth when the order is sent ($25),
        // so a jump in the price afterwards doesn't let it through
        sell = 1;
        order_dollars = 75;
        @(negedge clk);
        sell = 0;
        repeat (5) @(negedge clk);
        prices[31:0] = 15000;
        repeat (50) @(negedge clk);
        check(status == 4 && cash == 995000 && holdings[63:0] == 64'h80000000,
              "price jump during a sell");

        // The whole account in one order, and a dollar too much
        rst = 1;
        @(negedge clk);
        rst = 0;
        order(1, 0, 0, 10001, 3);
        order(1, 0, 0, 10000, 1);
        check(cash == 0, "$10,000 order");
        if (errors == 0) $display("ALL TESTS PASSED");
        else $display("%0d TEST(S) FAILED", errors);
        $finish;
    end
endmodule
