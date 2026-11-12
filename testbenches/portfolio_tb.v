`timescale 1ns / 1ps

// Testbench for portfolio.
// Checks good trades, and each kind of rejected trade.
// START_CASH is $100,000.00.
module portfolio_tb(
    );
    reg clk = 0, rst = 1;
    reg buy = 0, sell = 0;
    reg [1:0] sel_index = 0;
    reg [15:0] qty = 1;
    reg sell_all = 0, market_open = 1;
    reg [95:0] prices_flat;
    wire [31:0] cash;
    wire [47:0] holdings_flat;
    wire trade_done, trade_rejected;

    portfolio #(.START_CASH(32'd10_000_000)) dut (
        .clk           (clk),
        .rst           (rst),
        .buy           (buy),
        .sell          (sell),
        .sel_index     (sel_index),
        .qty           (qty),
        .sell_all      (sell_all),
        .market_open   (market_open),
        .prices_flat   (prices_flat),
        .cash          (cash),
        .holdings_flat (holdings_flat),
        .trade_done    (trade_done),
        .trade_rejected(trade_rejected)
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

    // Count the good and rejected trades
    integer done_count   = 0;
    integer reject_count = 0;
    always @(posedge clk) begin
        if (trade_done)     done_count   = done_count + 1;
        if (trade_rejected) reject_count = reject_count + 1;
    end

    task do_buy;
    begin
    buy = 1; @(posedge clk); #1;
    buy = 0; repeat (3) @(posedge clk); #1;
    end
    endtask

    task do_sell;
    begin
    sell = 1; @(posedge clk); #1;
    sell = 0; repeat (3) @(posedge clk); #1;
    end
    endtask

    initial begin
    $dumpfile("portfolio_tb.vcd");
    $dumpvars(0, portfolio_tb);

    // S&P $6,000.00, NASDAQ $20,000.00, Dow $45,000.00
    prices_flat = {32'd4_500_000, 32'd2_000_000, 32'd600_000};

    // 1. Reset sets the start cash
    repeat (3) @(posedge clk);
    rst = 0;
    #1;
    check(cash, 10_000_000, "start cash");

    // 2. Buy 1 S&P
    sel_index = 0; qty = 1;
    do_buy;
    check(cash, 9_400_000, "buy 1 S&P: cash");
    check(holdings_flat[15:0], 1, "buy 1 S&P: holding");
    check(done_count, 1, "buy 1 S&P: trade_done");

    // 3. Buy 25 S&P costs $150,000: not enough cash
    qty = 25;
    do_buy;
    check(reject_count, 1, "buy without cash: rejected");
    check(cash, 9_400_000, "buy without cash: cash same");

    // 4. Sell 5 S&P, but only 1 is owned
    qty = 5;
    do_sell;
    check(reject_count, 2, "oversell: rejected");
    check(holdings_flat[15:0], 1, "oversell: holding same");

    // 5. Buy 2 Dow
    sel_index = 2; qty = 2;
    do_buy;
    check(cash, 400_000, "buy 2 Dow: cash");
    check(holdings_flat[47:32], 2, "buy 2 Dow: holding");

    // 6. Price change, then sell all Dow at $46,000.00
    prices_flat[95:64] = 32'd4_600_000;
    sell_all = 1; qty = 1;
    do_sell;
    sell_all = 0;
    check(cash, 9_600_000, "sell all Dow: cash");
    check(holdings_flat[47:32], 0, "sell all Dow: holding");

    // 7. Market closed: no trades
    market_open = 0;
    sel_index = 0; qty = 1;
    do_buy;
    check(reject_count, 3, "market closed: rejected");
    check(cash, 9_600_000, "market closed: cash same");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
