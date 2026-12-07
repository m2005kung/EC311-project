`timescale 1ns / 1ps

// Randomized testbench for portfolio.
// Sends random orders while the prices, quotes, market, and reset also change
// at random, even in the middle of an order. A simple model works out
// what each order should do, and the account is checked on every clock.
module portfolio_rand_tb(
    );
    localparam CLOCKS  = 400_000;
    localparam PENDING = 3'd6;

    reg clk = 0, rst = 1, market_open = 1, buy = 0, sell = 0;
    reg [1:0] stock = 0;
    reg [13:0] order_dollars = 0;
    reg [95:0] prices = {32'd42818, 32'd53090, 32'd60006};
    reg [2:0] valid = 3'b111;
    wire [63:0] cash;
    wire [191:0] holdings, position_values;
    wire [65:0] total;
    wire [2:0] status;

    portfolio p0(clk, rst, market_open, buy, sell, stock, order_dollars,
                 prices, valid, cash, holdings, position_values, total, status);

    // The model: what the account should be
    reg [63:0] m_cash = 1000000;
    reg [63:0] m_shares [0:2];
    reg [2:0]  m_status = 0;
    reg        m_buy = 0;            // the order being processed
    reg [1:0]  m_stock = 0;
    reg [31:0] m_price = 0;
    reg [63:0] m_cents = 0;

    integer errors = 0, seed = 311;
    integer i, r, wait_clocks = 0, fills = 0, rejects = 0, moved = 0;
    reg [127:0] qty, value, old_value, new_value;
    reg price_moved = 0;

    function integer rand(input integer n);   // 0 to n-1
        rand = $unsigned($random(seed)) % n;
    endfunction

    task check(input ok, input [8*40-1:0] name);
    begin
    if (ok !== 1'b1) begin
        errors = errors + 1;
        if (errors <= 10)
            $display("FAIL %0s: clock %0d, cash %0d, expected %0d", name, i, cash, m_cash);
    end
    end
    endtask

    // New random inputs for the next clock
    task drive;
    begin
    rst  = (rand(5000) == 0);
    buy  = 0;
    sell = 0;
    if (rand(8) == 0) begin
        r    = rand(20);
        buy  = (r < 9) || (r == 19);      // 19 raises both
        sell = (r >= 9);
        stock = (rand(20) == 0) ? 2'd3 : rand(3);
        case (rand(4))
            0: order_dollars = rand(16384);
            1: order_dollars = rand(5);
            default: order_dollars = rand(1500);
        endcase
        // Often sell about the whole position, to test the edge
        if (sell && !buy && stock < 3 && rand(3) == 0)
            order_dollars = position_values[64*stock +: 64] / 100 + rand(2);
    end
    if (rand(30) == 0) begin
        r = rand(3);
        case (rand(12))
            0: prices[32*r +: 32] = 0;
            1: prices[32*r +: 32] = 1 + rand(3);
            2: prices[32*r +: 32] = $random(seed);
            default: prices[32*r +: 32] = 20000 + rand(60000);
        endcase
        price_moved = 1;
    end
    if (rand(200) == 0) valid = $random(seed);
    else if (rand(50) == 0) valid = 3'b111;
    market_open = (rand(20) != 0);
    end
    endtask

    // What the model does on one clock
    task step;
    begin
    if (rst) begin
        m_cash = 1000000;
        for (r = 0; r < 3; r = r + 1) m_shares[r] = 0;
        m_status = 0;
    end
    else if (m_status == PENDING) begin
        wait_clocks = wait_clocks + 1;
        check(wait_clocks <= 60, "order finishes in time");
        if (status != PENDING)
            finish_order;
    end
    else if (buy || sell) begin
        if (buy == sell || stock == 3 || order_dollars == 0)
            m_status = 5;
        else if (!market_open || !valid[stock] || prices[32*stock +: 32] == 0)
            m_status = 2;
        else if (buy && order_dollars * 64'd100 > m_cash)
            m_status = 3;
        else begin
            m_buy   = buy;
            m_stock = stock;
            m_price = prices[32*stock +: 32];     // the whole order uses this price
            m_cents = order_dollars * 64'd100;
            m_status = PENDING;
            wait_clocks = 0;
            price_moved = 0;
        end
    end
    end
    endtask

    // Work out the result of the order at the price it was sent at
    task finish_order;
    begin
    qty       = ((m_cents << 32) + (m_price >> 1)) / m_price;
    value     = m_shares[m_stock] * {96'b0, m_price} + 128'd2147483648;
    old_value = m_cash + (value >> 32);
    if (m_buy && m_shares[m_stock] + qty > 128'hffffffffffffffff)
        m_status = 5;
    else if (m_buy) begin
        m_cash = m_cash - m_cents;
        m_shares[m_stock] = m_shares[m_stock] + qty;
        m_status = 1;
    end
    else if (m_cents > (value >> 32))
        m_status = 4;
    else begin
        m_cash = m_cash + m_cents;
        m_shares[m_stock] = (qty >= m_shares[m_stock]) ? 0 : m_shares[m_stock] - qty;
        m_status = 1;
    end
    if (m_status == 1) begin
        // Using the account's own numbers: a trade may not make or lose money
        value     = holdings[64*m_stock +: 64] * {96'b0, m_price} + 128'd2147483648;
        new_value = cash + (value >> 32);
        check(new_value <= old_value + 1 && old_value <= new_value + 1,
              "trade keeps the value within 1 cent");
        fills = fills + 1;
        if (price_moved) moved = moved + 1;
    end
    else
        rejects = rejects + 1;
    end
    endtask

    initial begin
    for (r = 0; r < 3; r = r + 1) m_shares[r] = 0;
    repeat (2) @(negedge clk);
    for (i = 0; i < CLOCKS && errors < 50; i = i + 1) begin
        drive;
        @(negedge clk);
        step;
        check(status == m_status, "order status");
        check(cash == m_cash, "cash");
        check(holdings == {m_shares[2], m_shares[1], m_shares[0]}, "shares");
        check(total == {2'b0, cash} + position_values[63:0] + position_values[127:64]
                       + position_values[191:128], "total is cash plus positions");
    end
    // The random test has to reach the interesting cases to mean anything
    if (errors == 0)
        check(fills > 1000 && rejects > 500 && moved > 500, "enough orders tested");
    $display("%0d fills, %0d rejected at the end, %0d with a price change", fills, rejects, moved);
    if (errors == 0)
        $display("ALL TESTS PASSED");
    else
        $display("%0d TEST(S) FAILED", errors);
    $finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
