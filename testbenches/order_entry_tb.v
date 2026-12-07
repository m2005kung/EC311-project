`timescale 1ns / 1ps

// Testbench for order_entry.
// Types orders one key at a time and checks what gets sent to portfolio.
module order_entry_tb(
    );
    reg clk = 0, rst = 1;
    reg key_press = 0;
    reg [7:0] key_code = 0;
    reg sw_buy = 0, sw_sell = 0;
    reg [10:0] sw_dollars = 11'd25;
    wire buy, sell, typing, typing_sell, hold_index;
    wire [13:0] order_dollars, shown_dollars;

    order_entry oe0(clk, rst, key_press, key_code, sw_buy, sw_sell, sw_dollars,
                    buy, sell, order_dollars, typing, typing_sell,
                    shown_dollars, hold_index);

    localparam B = 8'h32, S = 8'h1B, ENTER = 8'h5A, BACK = 8'h66, ESC = 8'h76;

    integer errors = 0, k, r_bad;

    // Count the orders and remember the last amount
    integer buys = 0, sells = 0, sent = 0;
    always @(posedge clk) begin
        if (buy)  buys  = buys + 1;
        if (sell) sells = sells + 1;
        if (buy || sell) begin
            sent = order_dollars;
        end
    end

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

    task key(input [7:0] code);
    begin
    @(negedge clk);
    key_code = code; key_press = 1;
    @(negedge clk);
    key_press = 0;
    repeat (3) @(negedge clk);
    end
    endtask

    // The key for a digit
    function [7:0] dk(input integer d);
        case (d)
            0: dk = 8'h45;  1: dk = 8'h16;  2: dk = 8'h1E;  3: dk = 8'h26;
            4: dk = 8'h25;  5: dk = 8'h2E;  6: dk = 8'h36;  7: dk = 8'h3D;
            8: dk = 8'h3E;  default: dk = 8'h46;
        endcase
    endfunction

    task pulse_sw_buy;
    begin
    @(negedge clk) sw_buy = 1;
    @(negedge clk) sw_buy = 0;
    @(negedge clk);
    end
    endtask

    initial begin
    $dumpfile("order_entry_tb.vcd");
    $dumpvars(0, order_entry_tb);
    repeat (3) @(negedge clk);
    rst = 0;

    // 1. Not typing: digits and Enter do nothing, the switch amount shows
    key(dk(5)); key(ENTER);
    check(buys + sells, 0, "no order without B or S");
    check(shown_dollars, 25, "switch amount shown");

    // 2. B 1 2 3 Enter buys $123
    key(B);
    check({typing, typing_sell}, 2'b10, "B starts a buy");
    key(dk(1)); key(dk(2)); key(dk(3));
    check(shown_dollars, 123, "typed amount shown");
    key(ENTER);
    check(buys, 1, "Enter sends one buy");
    check(sent, 123, "buy is $123");
    check(typing, 0, "typing is over");
    check(shown_dollars, 123, "amount stays on the screen");

    // 3. Enter again sends nothing
    key(ENTER);
    check(buys + sells, 1, "second Enter does nothing");

    // 4. S 7 0 Enter sells $70
    key(S); key(dk(7)); key(dk(0)); key(ENTER);
    check(sells, 1, "S sells");
    check(sent, 70, "sell is $70");

    // 5. Esc cancels, and the next order starts empty
    key(B); key(dk(9)); key(ESC);
    check(typing, 0, "Esc cancels");
    check(buys + sells, 2, "cancel sends nothing");
    key(B);
    check(shown_dollars, 0, "new order starts at 0");

    // 6. Enter with no amount waits, B and S do nothing while typing
    key(ENTER);
    check(typing, 1, "Enter at 0 keeps typing");
    key(S);
    check(typing_sell, 0, "S ignored while typing a buy");

    // 7. Backspace
    key(dk(4)); key(dk(5)); key(BACK);
    check(shown_dollars, 4, "Backspace takes a digit");
    key(BACK); key(BACK);
    check(shown_dollars, 0, "Backspace at 0 stays 0");

    // 8. Every digit key
    for (k = 1; k <= 9; k = k + 1) begin
        key(dk(k));
        check(shown_dollars, k, "digit key");
        key(BACK);
    end

    // 9. The most is 16383: the digit past it is ignored
    key(dk(1)); key(dk(6)); key(dk(3)); key(dk(8)); key(dk(4));
    check(shown_dollars, 1638, "16384 doesn't fit");
    key(dk(3));
    check(shown_dollars, 16383, "16383 fits");
    key(dk(0));
    check(shown_dollars, 16383, "a sixth digit is ignored");

    // 10. The switches can't trade while typing
    pulse_sw_buy;
    check(buys, 1, "switch buy ignored while typing");
    check(hold_index, 1, "index held while typing");
    key(ENTER);
    check(sent, 16383, "full amount sent");
    check(hold_index, 0, "index free after the order");

    // 11. The switches trade with their own amount afterwards
    pulse_sw_buy;
    check(buys, 3, "switch buy works");
    check(sent, 25, "with the switch amount");
    check(shown_dollars, 25, "switch amount shown again");

    // 12. Changing the switch amount also shows it again
    key(B); key(dk(8)); key(ENTER);
    check(shown_dollars, 8, "typed amount shown");
    @(negedge clk) sw_dollars = 11'd26;
    repeat (2) @(negedge clk);
    check(shown_dollars, 26, "new switch amount shown");

    // 13. Backspace divides by 10 exactly for every amount
    key(B);
    r_bad = 0;
    for (k = 0; k <= 16383; k = k + 1) begin
        oe0.amount = k;
        #1 if (oe0.shorter !== k / 10) r_bad = r_bad + 1;
    end
    check(r_bad, 0, "divide by 10");

    // 14. Reset cancels
    @(negedge clk) rst = 1;
    @(negedge clk) rst = 0;
    @(negedge clk);
    check(typing, 0, "reset cancels typing");
    check(buys + sells, 5, "no extra orders");

    if (errors == 0)
        $display("ALL TESTS PASSED");
    else
        $display("%0d TEST(S) FAILED", errors);
    $finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
