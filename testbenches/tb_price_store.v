`timescale 1ns / 1ps
// tb_price_store: stores prices, and freezes them while the market is closed.

module tb_price_store;

    reg         clk = 0;
    reg         rst = 1;
    reg         freeze = 0;
    reg         price_valid = 0;
    reg  [1:0]  price_index = 0;
    reg  [31:0] price_cents = 0;
    wire [95:0] prices_flat;
    wire        price_update;
    wire [1:0]  update_index;

    always #5 clk = ~clk;

    price_store dut (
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

    integer update_count = 0;
    always @(posedge clk) if (price_update) update_count = update_count + 1;

    task send_price(input [1:0] idx, input [31:0] cents);
        begin
            price_index = idx; price_cents = cents; price_valid = 1;
            @(posedge clk); #1;
            price_valid = 0;
            repeat (2) @(posedge clk); #1;
        end
    endtask

    initial begin
        $dumpfile("tb_price_store.vcd");
        $dumpvars(0, tb_price_store);

        repeat (3) @(posedge clk);
        rst = 0;
        #1;
        check(prices_flat[31:0], 600_000, "reset price S&P");

        send_price(0, 612_345);
        check(prices_flat[31:0], 612_345, "S&P stored");
        check(update_count, 1, "update pulse");
        check(update_index, 0, "update index");

        send_price(2, 4_400_000);
        check(prices_flat[95:64], 4_400_000, "Dow stored");
        check(prices_flat[31:0], 612_345, "S&P unchanged");

        // Market closed: keep the overnight price
        freeze = 1;
        send_price(0, 1);
        check(prices_flat[31:0], 612_345, "frozen price kept");
        check(update_count, 2, "no update while frozen");
        freeze = 0;

        // Index 3 does not exist: ignore it
        send_price(3, 123);
        check(update_count, 2, "index 3 ignored");

        finish;
    end

endmodule
