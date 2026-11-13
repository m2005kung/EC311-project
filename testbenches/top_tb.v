`timescale 1ns / 1ps

// Testbench for top (the whole system).
// Sends time and price packets over UART and checks the clock, the
// market LED, and the stored price, then closes the market and checks
// that prices are frozen.
module top_tb(
    );
    // Small clock frequency so the 1 Hz tick is fast
    localparam CLK_FREQ     = 1_000_000;
    localparam BAUD         = 100_000;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD;

    reg clk = 0, cpu_rst_n = 0;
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
        .uart_rx_in(uart_rx_in)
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

    @(negedge clk) sw[15] = 1;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    check(dut.holdings_flat[31:0], 1, "one SPY share bought");
    check(dut.cash_cents, 400_000, "cash after buy");
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    check(dut.holdings_flat[31:0], 1, "held buy switch only trades once");
    sw[15] = 0;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    send_packet(8'h00, 32'd650_000);
    check(dut.total_cents[63:0], 1_050_000, "holding marked to latest price");
    @(negedge clk) sw[12] = 1;
    repeat (CLK_FREQ / 50 + 10) @(negedge clk);
    check(dut.holdings_flat[31:0], 0, "SPY share sold");
    check(dut.cash_cents, 1_050_000, "sale uses latest quote");

    // 3. Market closed at 17:00: new prices are ignored
    send_packet(8'h10, {8'd17, 8'd0, 8'd0, 8'd0});
    check(led[0], 0, "market closed LED");
    send_packet(8'h00, 32'd123_456);
    check(dut.prices_flat[31:0], 650_000, "price frozen while closed");

    finish;
    end

    always #5 clk = ~clk;   // 10 ns period (top is told CLK_FREQ is 1 MHz)
endmodule
