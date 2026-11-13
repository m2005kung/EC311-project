`timescale 1ns / 1ps

// Testbench for chart_history.
// Sends 40 minutes of made-up prices (4 per minute for each index), then
// reads the memory back and checks each minute's close and the day range.
// Then sets the clock back to 9:30 to check that a new session starts,
// and checks that prices are ignored while the market is closed.
module chart_history_tb(
    );
    reg clk = 0, rst = 1;
    reg price_update = 0, market_open = 1;
    reg [1:0] update_index = 0;
    reg [95:0] prices_flat = 0;
    reg [4:0] hh = 9;
    reg [5:0] mm = 30;
    reg [10:0] rd_addr = 0;
    reg [1:0] meta_index = 0;
    wire [31:0] rd_data;
    wire meta_has;
    wire [8:0] meta_first, meta_last;
    wire [31:0] meta_min, meta_max;

    chart_history hist0(clk, rst, price_update, update_index, prices_flat, hh, mm, market_open,
                        rd_addr, rd_data,
                        meta_index, meta_has, meta_first, meta_last, meta_min, meta_max);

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

    // Made-up price for index i at minute t, sample s (0-3)
    function [31:0] fake_price(input integer i, input integer t, input integer s);
    begin
    fake_price = 40000 + 10000 * i + ((t * 37 + s * 11 + i * 5) % 97) * 3 + t * 2;
    end
    endfunction

    // One price update, as price_store would send it
    task send(input integer i, input [31:0] cents);
    begin
    @(negedge clk) prices_flat[32*i +: 32] = cents; update_index = i; price_update = 1;
    @(negedge clk) price_update = 0;
    repeat (3) @(negedge clk);
    end
    endtask

    // Set the board clock to session minute t
    task set_minute(input integer t);
    begin
    hh = 9 + (30 + t) / 60;
    mm = (30 + t) % 60;
    end
    endtask

    reg [31:0] lo, hi;
    integer i, t, s, bad;

    initial begin
    $dumpfile("chart_history_tb.vcd");
    $dumpvars(0, chart_history_tb);
    repeat (3) @(negedge clk);
    rst = 0;

    // 1. Send 40 minutes, 4 prices a minute for each index
    for (t = 0; t < 40; t = t + 1) begin
        set_minute(t);
        for (s = 0; s < 4; s = s + 1)
            for (i = 0; i < 3; i = i + 1)
                send(i, fake_price(i, t, s));
    end

    // 2. Day range and minutes for each index
    for (i = 0; i < 3; i = i + 1) begin
        meta_index = i; #1;
        lo = 32'hFFFF_FFFF; hi = 0;
        for (t = 0; t < 40; t = t + 1)
            for (s = 0; s < 4; s = s + 1) begin
                if (fake_price(i, t, s) < lo) lo = fake_price(i, t, s);
                if (fake_price(i, t, s) > hi) hi = fake_price(i, t, s);
            end
        check(meta_has, 1, "has data");
        check(meta_first, 0, "first minute");
        check(meta_last, 39, "last minute");
        check(meta_min, lo, "day low");
        check(meta_max, hi, "day high");
    end

    // 3. Every minute's close is its last price
    bad = 0;
    for (i = 0; i < 3; i = i + 1)
        for (t = 0; t < 40; t = t + 1) begin
            @(negedge clk) rd_addr = {i[1:0], t[8:0]};
            @(negedge clk);
            if (rd_data !== fake_price(i, t, 3)) bad = bad + 1;
        end
    check(bad, 0, "closes (120 minutes)");

    // 4. Clock goes back to 9:30 (a new replay): index 1 starts over
    set_minute(0);
    send(1, 50000);
    meta_index = 1; #1;
    check(meta_first, 0, "new session first minute");
    check(meta_last, 0, "new session last minute");
    check(meta_min, 50000, "new session low");
    check(meta_max, 50000, "new session high");

    // 5. Market closed: prices are ignored
    market_open = 0;
    send(1, 1);
    check(meta_min, 50000, "closed market ignored");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
