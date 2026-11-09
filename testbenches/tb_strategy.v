`timescale 1ns / 1ps
// tb_strategy: a rising price gives a buy, then a falling price gives a sell.
// Uses small windows (short = 2, long = 4) so the test is short.

module tb_strategy;

    reg         clk = 0;
    reg         rst = 1;
    reg         enable = 1;
    reg  [1:0]  watch_index = 0;
    reg         price_valid = 0;
    reg  [1:0]  price_index = 0;
    reg  [95:0] prices_flat = 0;
    wire        buy;
    wire        sell;
    wire [1:0]  last_action;

    always #5 clk = ~clk;

    strategy #(.SHORT_LOG2(1), .LONG_LOG2(2)) dut (
        .clk        (clk),
        .rst        (rst),
        .enable     (enable),
        .watch_index(watch_index),
        .price_valid(price_valid),
        .price_index(price_index),
        .prices_flat(prices_flat),
        .buy        (buy),
        .sell       (sell),
        .last_action(last_action)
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

    integer buy_count  = 0;
    integer sell_count = 0;
    integer first_buy  = -1;   // order of the first buy and the first sell
    integer first_sell = -1;
    integer price_num  = 0;
    always @(posedge clk) begin
        if (buy)  begin buy_count  = buy_count + 1;  if (first_buy  < 0) first_buy  = price_num; end
        if (sell) begin sell_count = sell_count + 1; if (first_sell < 0) first_sell = price_num; end
    end

    // New price for index 0, as price_store sends it
    task new_price(input [31:0] cents);
        begin
            prices_flat[31:0] = cents;
            price_index = 0; price_valid = 1;
            @(posedge clk); #1;
            price_valid = 0;
            repeat (3) @(posedge clk); #1;
            price_num = price_num + 1;
        end
    endtask

    integer i;
    initial begin
        $dumpfile("tb_strategy.vcd");
        $dumpvars(0, tb_strategy);

        repeat (3) @(posedge clk);
        rst = 0;

        for (i = 0; i < 6; i = i + 1) new_price(100_00);           // flat
        for (i = 0; i < 6; i = i + 1) new_price(100_00 + 500 * i); // rising
        for (i = 0; i < 8; i = i + 1) new_price(102_50 - 500 * i); // falling

        check(buy_count > 0, 1, "a buy on the rise");
        check(sell_count > 0, 1, "a sell on the fall");
        check(first_buy < first_sell, 1, "buy comes before sell");
        check(last_action, 2, "last action is sell");

        // TODO: with enable = 0, no buy or sell pulses.
        // TODO: prices for other indexes are ignored.

        finish;
    end

endmodule
