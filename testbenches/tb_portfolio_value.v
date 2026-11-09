`timescale 1ns / 1ps
// tb_portfolio_value: total value and profit or loss for a gain and a loss.

module tb_portfolio_value;

    reg  [31:0] cash;
    reg  [47:0] holdings_flat;
    reg  [95:0] prices_flat;
    wire [31:0] total_value;
    wire [31:0] pnl;
    wire [15:0] pnl_pct_bp;

    portfolio_value #(.START_CASH(32'd10_000_000)) dut (
        .cash         (cash),
        .holdings_flat(holdings_flat),
        .prices_flat  (prices_flat),
        .total_value  (total_value),
        .pnl          (pnl),
        .pnl_pct_bp   (pnl_pct_bp)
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

    initial begin
        $dumpfile("tb_portfolio_value.vcd");
        $dumpvars(0, tb_portfolio_value);

        // No trades
        cash          = 10_000_000;
        holdings_flat = 0;
        prices_flat   = {32'd4_500_000, 32'd2_000_000, 32'd600_000};
        #1;
        check(total_value, 10_000_000, "no trades: value");
        check($signed(pnl), 0, "no trades: pnl");
        check($signed(pnl_pct_bp), 0, "no trades: pct");

        // Bought 1 S&P at $6,000.00, now $6,100.00: +$100.00 = +0.10%
        cash          = 9_400_000;
        holdings_flat = {16'd0, 16'd0, 16'd1};
        prices_flat   = {32'd4_500_000, 32'd2_000_000, 32'd610_000};
        #1;
        check(total_value, 10_010_000, "gain: value");
        check($signed(pnl), 10_000, "gain: pnl");
        check($signed(pnl_pct_bp), 10, "gain: pct (0.10%)");

        // 2 NASDAQ + 1 Dow, prices fell: -$7,000.00 = -7.00%
        cash          = 1_000_000;
        holdings_flat = {16'd1, 16'd2, 16'd0};
        prices_flat   = {32'd4_400_000, 32'd1_950_000, 32'd600_000};
        #1;
        check(total_value, 9_300_000, "loss: value");
        check($signed(pnl), -700_000, "loss: pnl");
        check($signed(pnl_pct_bp), -700, "loss: pct (-7.00%)");

        finish;
    end

endmodule
