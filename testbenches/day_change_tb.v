`timescale 1ns / 1ps

// Testbench for day_change.
module day_change_tb(
    );
    reg clk = 0, rst = 1;
    reg [1:0] market_state = 2'd2;
    reg market_open = 1;
    reg price_update = 0;
    reg [1:0] update_index = 0;
    reg [95:0] prices_flat = 0;
    wire [2:0] has_open, down;
    wire [71:0] cents_flat;
    wire [47:0] bp_flat;

    day_change dut (clk, rst, market_state, market_open, price_update, update_index,
                    prices_flat, has_open, down, cents_flat, bp_flat);

    integer errors = 0;

    task check(input [63:0] got, input [63:0] expected, input [8*48-1:0] name);
    begin
    if (got !== expected) begin
        errors = errors + 1;
        $display("FAIL %0s: got %0d, expected %0d", name, got, expected);
    end
    else
        $display("pass %0s", name);
    end
    endtask

    // Store a new price for one index
    task price(input [1:0] index, input [31:0] cents);
    begin
    @(negedge clk);
    prices_flat[32*index +: 32] = cents;
    update_index = index;
    price_update = 1;
    @(negedge clk) price_update = 0;
    end
    endtask

    // Long enough for all three to be worked out again
    task settle;
    begin
    repeat (200) @(negedge clk);
    end
    endtask

    initial begin
    repeat (3) @(negedge clk);
    rst = 0;

    // 1. Nothing yet
    settle;
    check(has_open, 0, "no open prices");
    check(bp_flat, 0, "no change");

    // 2. Opens: SPY $600.00, QQQ $530.00, DIA $428.00
    price(0, 60000); price(1, 53000); price(2, 42800);
    settle;
    check(has_open, 3'b111, "all three opened");
    check(bp_flat[15:0], 0, "SPY 0.00 %");

    // 3. SPY up $2.40 = +0.40 %
    price(0, 60240);
    settle;
    check(cents_flat[23:0], 240, "SPY +$2.40");
    check(bp_flat[15:0], 40, "SPY +0.40 %");
    check(down[0], 0, "SPY is up");

    // 4. QQQ down $1.27 = -0.2396 %, rounds to -0.24 %
    price(1, 52873);
    settle;
    check(cents_flat[47:24], 127, "QQQ -$1.27");
    check(bp_flat[31:16], 24, "QQQ -0.24 %");
    check(down[1], 1, "QQQ is down");

    // 5. The next price is not a new open
    price(2, 43228);
    settle;
    check(bp_flat[47:32], 100, "DIA +1.00 % (open stays $428.00)");

    // 6. OPENS SOON clears the opens for the next day
    @(negedge clk) market_state = 2'd1;
    settle;
    check(has_open, 0, "opens soon clears");
    check(bp_flat, 0, "change back to zero");

    if (errors == 0)
        $display("ALL TESTS PASSED");
    else
        $display("%0d TEST(S) FAILED", errors);
    $finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
