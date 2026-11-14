`timescale 1ns / 1ps

// Testbench for chart_history.
// Sends 40 minutes of made-up prices (one every 15 seconds for each index),
// then reads both memories back: each minute's close, each second's price
// and tag, and the first and last minute and second. Then it sends prices
// 2048 seconds later to check the seconds ring wraps around with a new
// tag, sets the clock back to 9:30 for a new session, and checks that
// prices are ignored while the market is closed.
module chart_history_tb(
    );
    reg clk = 0, rst = 1;
    reg price_update = 0, market_open = 1;
    reg [1:0] update_index = 0;
    reg [95:0] prices_flat = 0;
    reg [4:0] hh = 9;
    reg [5:0] mm = 30, ss = 0;
    reg [10:0] rd_addr = 0;
    reg [12:0] rd_sec_addr = 0;
    reg [1:0] meta_index = 0;
    wire [31:0] rd_data;
    wire [35:0] rd_sec_data;
    wire meta_has;
    wire [8:0] meta_first, meta_last;
    wire [14:0] meta_first_s, meta_last_s;

    chart_history hist0(clk, rst, price_update, update_index, prices_flat, hh, mm, ss, market_open,
                        rd_addr, rd_data, rd_sec_addr, rd_sec_data,
                        meta_index, meta_has, meta_first, meta_last, meta_first_s, meta_last_s);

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

    // Made-up price for index i at session second s
    function [31:0] fake_price(input integer i, input integer s);
    begin
    fake_price = 40000 + 10000 * i + ((s * 37 + i * 5) % 97) * 3;
    end
    endfunction

    // Set the board clock to session second s (second 0 is 9:30:00)
    task set_second(input integer s);
    begin
    hh = 9 + (30 + s / 60) / 60;
    mm = (30 + s / 60) % 60;
    ss = s % 60;
    end
    endtask

    // One price update, as price_store would send it
    task send(input integer i, input [31:0] cents);
    begin
    @(negedge clk) prices_flat[32*i +: 32] = cents; update_index = i; price_update = 1;
    @(negedge clk) price_update = 0;
    end
    endtask

    integer i, t, s, bad;

    initial begin
    $dumpfile("chart_history_tb.vcd");
    $dumpvars(0, chart_history_tb);
    repeat (3) @(negedge clk);
    rst = 0;

    // 1. 40 minutes: a price every 15 seconds for each index
    for (s = 0; s < 2400; s = s + 15) begin
        set_second(s);
        for (i = 0; i < 3; i = i + 1)
            send(i, fake_price(i, s));
    end

    // 2. First and last minute and second
    for (i = 0; i < 3; i = i + 1) begin
        meta_index = i; #1;
        check(meta_has, 1, "has data");
        check(meta_first, 0, "first minute");
        check(meta_last, 39, "last minute");
        check(meta_first_s, 0, "first second");
        check(meta_last_s, 2385, "last second");
    end

    // 3. Each minute's close is its last price (second 45 of the minute)
    bad = 0;
    for (i = 0; i < 3; i = i + 1)
        for (t = 0; t < 40; t = t + 1) begin
            @(negedge clk) rd_addr = {i[1:0], t[8:0]};
            @(negedge clk);
            if (rd_data !== fake_price(i, 60 * t + 45)) bad = bad + 1;
        end
    check(bad, 0, "minute closes (120 minutes)");

    // 4. Seconds memory: price and tag (second / 2048)
    bad = 0;
    for (i = 0; i < 3; i = i + 1)
        for (s = 360; s < 2400; s = s + 15) begin
            @(negedge clk) rd_sec_addr = {i[1:0], s[10:0]};
            @(negedge clk);
            if (rd_sec_data !== {s[14:11], fake_price(i, s)}) bad = bad + 1;
        end
    check(bad, 0, "seconds with tags");

    // 5. Second 2400 + 2048 lands in the same slot as 2400, with tag 2
    set_second(2400 + 2048);
    send(0, 12345);
    @(negedge clk) rd_sec_addr = {2'd0, 11'd352};         // 2400 mod 2048
    @(negedge clk);
    check(rd_sec_data[35:32], 2, "ring wraps: new tag");
    check(rd_sec_data[31:0], 12345, "ring wraps: new price");

    // 6. Clock goes back to 9:30 (a new replay): index 1 starts over
    set_second(0);
    send(1, 50000);
    meta_index = 1; #1;
    check(meta_first, 0, "new session first minute");
    check(meta_last, 0, "new session last minute");
    check(meta_last_s, 0, "new session last second");

    // 7. Market closed: prices are ignored
    market_open = 0;
    set_second(30);
    send(1, 1);
    #1 check(meta_last_s, 0, "closed market ignored");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
