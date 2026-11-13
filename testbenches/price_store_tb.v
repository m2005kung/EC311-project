`timescale 1ns / 1ps

// Testbench for price_store.
// Checks that prices are stored, and that they freeze while the market is closed.
module price_store_tb(
    );
    reg clk = 0, rst = 1, freeze = 0, price_valid = 0;
    reg [1:0] price_index = 0;
    reg [31:0] price_cents = 0;
    wire [95:0] prices_flat;
    wire price_update;
    wire [1:0] update_index;

    price_store ps0(
        .clk         (clk),
        .rst         (rst),
        .freeze      (freeze),
        .price_valid (price_valid),
        .price_index (price_index),
        .price_cents (price_cents),
        .prices_flat (prices_flat),
        .price_update(price_update),
        .update_index(update_index)
    );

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

    // Count the update pulses
    integer update_count = 0;
    always @(posedge clk) if (price_update) update_count = update_count + 1;

    // Send one price, like packet_parser does
    task send_price(input [1:0] idx, input [31:0] cents);
    begin
    price_index = idx; price_cents = cents; price_valid = 1;
    @(posedge clk); #1;
    price_valid = 0;
    repeat (2) @(posedge clk); #1;
    end
    endtask

    initial begin
    $dumpfile("price_store_tb.vcd");
    $dumpvars(0, price_store_tb);

    // 1. Reset price
    repeat (3) @(posedge clk);
    rst = 0;
    #1;
    check(prices_flat[31:0], 600_000, "reset price S&P");

    // 2. Store a price
    send_price(0, 612_345);
    check(prices_flat[31:0], 612_345, "S&P stored");
    check(update_count, 1, "update pulse");
    check(update_index, 0, "update index");

    // 3. Store another index, the first one stays
    send_price(2, 4_400_000);
    check(prices_flat[95:64], 4_400_000, "Dow stored");
    check(prices_flat[31:0], 612_345, "S&P unchanged");

    // 4. Market closed: keep the overnight price
    freeze = 1;
    send_price(0, 1);
    check(prices_flat[31:0], 612_345, "frozen price kept");
    check(update_count, 2, "no update while frozen");
    freeze = 0;

    // 5. Index 3 does not exist, so it is ignored
    send_price(3, 123);
    check(update_count, 2, "index 3 ignored");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
