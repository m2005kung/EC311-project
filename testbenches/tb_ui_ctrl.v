`timescale 1ns / 1ps
// tb_ui_ctrl: index select with wrap-around, quantity presets, manual and auto mode.

module tb_ui_ctrl;

    reg         clk = 0;
    reg         rst = 1;
    reg         btn_prev = 0;
    reg         btn_next = 0;
    reg         btn_buy = 0;
    reg         btn_sell = 0;
    reg  [1:0]  sw_qty = 0;
    reg         sw_sell_all = 0;
    reg         auto_mode = 0;
    reg         auto_buy = 0;
    reg         auto_sell = 0;
    wire [1:0]  sel_index;
    wire [15:0] qty;
    wire        sell_all;
    wire        buy_req;
    wire        sell_req;

    always #5 clk = ~clk;

    ui_ctrl dut (
        .clk        (clk),
        .rst        (rst),
        .btn_prev   (btn_prev),
        .btn_next   (btn_next),
        .btn_buy    (btn_buy),
        .btn_sell   (btn_sell),
        .sw_qty     (sw_qty),
        .sw_sell_all(sw_sell_all),
        .auto_mode  (auto_mode),
        .auto_buy   (auto_buy),
        .auto_sell  (auto_sell),
        .sel_index  (sel_index),
        .qty        (qty),
        .sell_all   (sell_all),
        .buy_req    (buy_req),
        .sell_req   (sell_req)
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
    always @(posedge clk) begin
        if (buy_req)  buy_count  = buy_count + 1;
        if (sell_req) sell_count = sell_count + 1;
    end

    // One-cycle pulse on a signal
    `define PULSE(sig) begin sig = 1; @(posedge clk); #1; sig = 0; repeat (2) @(posedge clk); #1; end

    initial begin
        $dumpfile("tb_ui_ctrl.vcd");
        $dumpvars(0, tb_ui_ctrl);

        repeat (3) @(posedge clk);
        rst = 0;
        #1;
        check(sel_index, 0, "reset index");

        `PULSE(btn_next)
        check(sel_index, 1, "next -> 1");
        `PULSE(btn_next)
        `PULSE(btn_next)
        check(sel_index, 0, "next wraps 2 -> 0");
        `PULSE(btn_prev)
        check(sel_index, 2, "prev wraps 0 -> 2");

        // Start at 3: sw_qty is already 0, and an always @* block only runs on a change
        sw_qty = 3; #1; check(qty, 25, "qty preset 3");
        sw_qty = 2; #1; check(qty, 10, "qty preset 2");
        sw_qty = 1; #1; check(qty, 5,  "qty preset 1");
        sw_qty = 0; #1; check(qty, 1,  "qty preset 0");

        // Manual mode: buttons trade, the strategy does not
        `PULSE(btn_buy)
        `PULSE(btn_sell)
        `PULSE(auto_buy)
        check(buy_count, 1, "manual: button buy");
        check(sell_count, 1, "manual: button sell");

        // Auto mode: the strategy trades, the buttons do not
        auto_mode = 1;
        `PULSE(btn_buy)
        `PULSE(auto_buy)
        `PULSE(auto_sell)
        check(buy_count, 2, "auto: strategy buy only");
        check(sell_count, 2, "auto: strategy sell");

        finish;
    end

    `undef PULSE

endmodule
