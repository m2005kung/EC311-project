`timescale 1ns / 1ps
// tb_top: whole-system test. Sends a time packet and a price packet over
// UART, presses the buy button, and checks the portfolio.
// Run it after the other testbenches pass.

module tb_top;

    // Small clock frequency so the 1 Hz tick and the debounce are fast
    localparam CLK_FREQ     = 1_000_000;
    localparam BAUD         = 100_000;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD;

    reg         clk = 0;
    reg         cpu_rst_n = 0;
    reg         btn_c = 0, btn_u = 0, btn_d = 0, btn_l = 0, btn_r = 0;
    reg  [15:0] sw;   // set to 0 after time 0 (see below)
    reg         uart_rx_in = 1;
    wire [15:0] led;
    wire [6:0]  seg;
    wire        dp;
    wire [7:0]  an;
    wire [3:0]  vga_r, vga_g, vga_b;
    wire        vga_hs, vga_vs;

    always #5 clk = ~clk;

    top #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) dut (
        .clk_100mhz(clk),
        .cpu_rst_n (cpu_rst_n),
        .btn_c     (btn_c),
        .btn_u     (btn_u),
        .btn_d     (btn_d),
        .btn_l     (btn_l),
        .btn_r     (btn_r),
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

    // Hold a button long enough to pass the debounce (10 ms = 10,000 cycles here)
    task press_buy;
        begin
            btn_u = 1; repeat (15_000) @(posedge clk);
            btn_u = 0; repeat (15_000) @(posedge clk);
        end
    endtask

    initial begin
        $dumpfile("tb_top.vcd");
        $dumpvars(1, tb_top);   // top-level signals only, to keep the file small

        #1 sw = 16'h0000;   // X -> 0 after time 0, so every always @* block sees a change
        repeat (10) @(posedge clk);
        cpu_rst_n = 1;
        repeat (10) @(posedge clk);

        // Time sync: Monday 10:00:00, so the market is open
        send_packet(8'h10, {8'd10, 8'd0, 8'd0, 8'd0});
        check(dut.hh, 10, "time sync sets the clock");
        check(led[0], 1, "market open LED");

        // S&P 500 at $6,000.00
        send_packet(8'h00, 32'd600_000);
        check(dut.prices_flat[31:0], 600_000, "S&P price stored");

        // Buy 1 unit (sw[1:0] = 0 -> quantity 1)
        press_buy;
        check(dut.cash, 9_400_000, "cash after buy");
        check(dut.holdings_flat[15:0], 1, "S&P holding after buy");

        // TODO: sell, switch index with btn_l / btn_r, a rejected trade (led[3]),
        //       and a closed market (send a time packet for 17:00).

        finish;
    end

endmodule
