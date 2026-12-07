`timescale 1ns / 1ps

// Testbench for top (the whole system).
// Sends time and price packets over UART and checks the clock, the
// market LED, and the stored price, then closes the market and checks
// that prices are frozen. Then presses keys on the keyboard lines and
// flips SW0 to check which index the chart shows.
module top_tb(
    );
    // Small clock frequency so the 1 Hz tick is fast
    localparam CLK_FREQ     = 1_000_000;
    localparam BAUD         = 100_000;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD;

    reg clk = 0, cpu_rst_n = 0;
    reg btn_c = 0;                   // center button (next chart time range)
    reg ps2_clk = 1, ps2_data = 1;   // USB keyboard lines (idle high)
    reg [15:0] sw;   // set to 0 after time 0 (see below)
    reg uart_rx_in = 1;
    wire [15:0] led;
    wire [6:0] seg;
    wire dp;
    wire [7:0] an;
    wire [3:0] vga_r, vga_g, vga_b;
    wire vga_hs, vga_vs;

    top #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) dut (
        .clk_100mhz(clk),
        .cpu_rst_n (cpu_rst_n),
        .btn_c     (btn_c),
        .sw        (sw),
        .led       (led),
        .seg       (seg),
        .dp        (dp),
        .an        (an),
        .vga_r     (vga_r),
        .vga_g     (vga_g),
        .vga_b     (vga_b),
        .vga_hs    (vga_hs),
        .vga_vs    (vga_vs),
        .uart_rx_in(uart_rx_in),
        .ps2_clk   (ps2_clk),
        .ps2_data  (ps2_data)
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

    // Send one UART byte: start bit, 8 data bits (LSB first), stop bit
    task send_byte(input [7:0] b);
    integer i;
    begin
    uart_rx_in = 0; repeat (CLKS_PER_BIT) @(posedge clk);
    for (i = 0; i < 8; i = i + 1) begin
        uart_rx_in = b[i]; repeat (CLKS_PER_BIT) @(posedge clk);
    end
    uart_rx_in = 1; repeat (CLKS_PER_BIT) @(posedge clk);
    end
    endtask

    // Send a packet: A5, type, 4 payload bytes, then the XOR checksum
    task send_packet(input [7:0] pkt_type, input [31:0] payload);
    begin
    send_byte(8'hA5);
    send_byte(pkt_type);
    send_byte(payload[31:24]);
    send_byte(payload[23:16]);
    send_byte(payload[15:8]);
    send_byte(payload[7:0]);
    send_byte(pkt_type ^ payload[31:24] ^ payload[23:16] ^ payload[15:8] ^ payload[7:0]);
    repeat (20) @(posedge clk);
    end
    endtask

    // One keyboard code on the PS/2 lines: start, 8 bits, odd parity, stop
    task send_key(input [7:0] code);
    integer k;
    reg [10:0] bits;
    begin
    bits = {1'b1, ~^code, code, 1'b0};
    for (k = 0; k < 11; k = k + 1) begin
        ps2_data = bits[k];
        repeat (20) @(posedge clk);
        ps2_clk = 0;
        repeat (20) @(posedge clk);
        ps2_clk = 1;
    end
    repeat (50) @(posedge clk);
    end
    endtask

    initial begin
    $dumpfile("top_tb.vcd");
    $dumpvars(1, top_tb);   // top-level signals only, to keep the file small

    #1 sw = 16'h0000;   // X -> 0 after time 0, so every always @* block sees a change
    repeat (10) @(posedge clk);
    cpu_rst_n = 1;
    repeat (10) @(posedge clk);

    // 1. Time sync: Monday 10:00:00, so the market is open
    send_packet(8'h10, {8'd10, 8'd0, 8'd0, 8'd0});
    check(dut.hh, 10, "time sync sets the clock");
    check(led[0], 1, "market open LED");

    // 2. S&P 500 at $6,000.00
    send_packet(8'h00, 32'd600_000);
    check(dut.prices_flat[31:0], 600_000, "S&P price stored");

    // 3. Buy and sell $300 of SPY.
    @(negedge clk) sw[11:2] = 10'd299;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    @(negedge clk) sw[15] = 1;
    repeat (CLK_FREQ / 50 + 65) @(negedge clk);
    check(dut.holdings_flat[63:0], 214748365, "fractional SPY shares bought");
    check(dut.cash_cents, 970_000, "buy debits exactly $300");
    repeat (CLK_FREQ / 50 + 65) @(negedge clk);
    check(dut.cash_cents, 970_000, "held buy switch only trades once");
    sw[15] = 0;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    send_packet(8'h00, 32'd650_000);
    check(dut.total_cents[63:0], 1_002_500, "holding marked to latest price");
    @(negedge clk) sw[12] = 1;
    repeat (CLK_FREQ / 50 + 65) @(negedge clk);
    check(dut.position_cents_flat[63:0], 2500, "$25 of SPY remains after sale");
    check(dut.cash_cents, 1_000_000, "sell credits exactly $300");
    sw[12] = 0;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);

    // 4. Key 2 picks QQQ for trading too: $300 of QQQ at $500.00, not SPY.
    //    Key 1 goes back to SPY afterwards.
    send_packet(8'h01, 32'd50_000);
    send_key(8'h1E);
    check(dut.sel_index, 1, "key 2 -> trade QQQ");
    @(negedge clk) sw[15] = 1;
    repeat (CLK_FREQ / 50 + 65) @(negedge clk);
    check(dut.position_cents_flat[127:64], 30_000, "key-picked QQQ buy is $300");
    check(dut.position_cents_flat[63:0], 2500, "SPY untouched by QQQ buy");
    check(dut.cash_cents, 970_000, "QQQ buy debits $300");
    sw[15] = 0;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    send_key(8'h16);
    check(dut.sel_index, 0, "key 1 -> back to SPY");

    // Typed orders: B 1 2 0 Enter buys $120 of SPY. The 1 and 2 don't change
    // the index, and neither does SW0 while typing.
    send_key(8'h32);
    check(dut.typing, 1, "B starts an order");
    send_key(8'h16); send_key(8'hF0); send_key(8'h16);
    send_key(8'h1E); send_key(8'h45);
    check(dut.shown_dollars, 120, "typed $120");
    check(dut.sel_index, 0, "digits keep SPY");
    check(dut.kb_sel, 0, "digits don't reach the key selection");
    sw[0] = 1;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    check(dut.sel_index, 0, "SW0 ignored while typing");
    sw[0] = 0;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    send_key(8'h5A);
    repeat (65) @(negedge clk);
    check(dut.cash_cents, 958_000, "typed buy debits $120");
    check(dut.position_cents_flat[63:0], 14_500, "SPY goes up by $120");
    // S 1 2 0 Enter sells it back
    send_key(8'h1B); send_key(8'h16); send_key(8'h1E); send_key(8'h45); send_key(8'h5A);
    repeat (65) @(negedge clk);
    check(dut.cash_cents, 970_000, "typed sell credits $120");
    check(dut.position_cents_flat[63:0], 2500, "SPY back to $25");
    // Esc: no order, and 2 picks QQQ again afterwards
    send_key(8'h32); send_key(8'h16); send_key(8'h76); send_key(8'h5A);
    repeat (65) @(negedge clk);
    check(dut.cash_cents, 970_000, "Esc cancels the order");
    send_key(8'h1E);
    check(dut.sel_index, 1, "2 picks QQQ after Esc");
    send_key(8'h16);

    // 5. Market closed at 17:00: new prices are ignored
    send_packet(8'h10, {8'd17, 8'd0, 8'd0, 8'd0});
    check(led[0], 0, "market closed LED");
    send_packet(8'h00, 32'd123_456);
    check(dut.prices_flat[31:0], 650_000, "price frozen while closed");

    // 6. Key 2 on the keyboard picks QQQ for the chart, key 3 picks DIA
    check(dut.sel_index, 0, "chart starts on SPY");
    send_key(8'h1E);
    check(dut.sel_index, 1, "key 2 -> chart QQQ");
    send_key(8'h26);
    check(dut.sel_index, 2, "key 3 -> chart DIA");

    // 7. Flipping SW0 still works after a key (last change wins).
    //    The switches are debounced for 20 ms (CLK_FREQ / 50 clocks).
    sw[0] = 1;
    repeat (CLK_FREQ / 50 + 10) @(posedge clk);
    check(dut.sel_index, 1, "SW0 on -> chart QQQ");

    // 8. Chart time range: starts on 1D (5). Right arrow wraps to 1m (0),
    //    BTNC steps to 5m (1), left arrow goes back to 1m (0).
    check(dut.chart_range, 5, "range starts on 1D");
    send_key(8'hE0); send_key(8'h74);
    check(dut.chart_range, 0, "right arrow -> 1m");
    send_key(8'hE0); send_key(8'hF0); send_key(8'h74);
    check(dut.chart_range, 0, "releasing the arrow does nothing");
    btn_c = 1; repeat (CLK_FREQ / 50 + 10) @(posedge clk);
    btn_c = 0; repeat (CLK_FREQ / 50 + 10) @(posedge clk);
    check(dut.chart_range, 1, "BTNC -> 5m");
    send_key(8'hE0); send_key(8'h6B);
    check(dut.chart_range, 0, "left arrow -> 1m");

    finish;
    end

    always #5 clk = ~clk;   // 10 ns period (top is told CLK_FREQ is 1 MHz)
endmodule
