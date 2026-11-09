`timescale 1ns / 1ps
// tb_market_status: state and countdown at the important times of the week.

module tb_market_status;

    reg  [4:0] hh = 0;
    reg  [5:0] mm = 0;
    reg  [5:0] ss = 0;
    reg  [2:0] weekday = 0;
    wire [1:0] market_state;
    wire       market_open;
    wire [6:0] cd_hh;
    wire [5:0] cd_mm;
    wire [5:0] cd_ss;

    market_status dut (
        .hh          (hh),
        .mm          (mm),
        .ss          (ss),
        .weekday     (weekday),
        .market_state(market_state),
        .market_open (market_open),
        .cd_hh       (cd_hh),
        .cd_mm       (cd_mm),
        .cd_ss       (cd_ss)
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

    localparam CLOSED = 0, OPENS_SOON = 1, OPEN = 2, CLOSING = 3;

    // Set the time, then check the state and the countdown
    task expect_at(input [2:0] d, input [4:0] h, input [5:0] m, input [5:0] s,
                   input [1:0] state, input [6:0] ch, input [5:0] cm, input [5:0] cs);
        begin
            weekday = d; hh = h; mm = m; ss = s;
            #1;
            $display("-- day %0d %02d:%02d:%02d", d, h, m, s);
            check(market_state, state, "  state");
            check(market_open, (state == OPEN || state == CLOSING), "  market_open");
            check(cd_hh, ch, "  cd_hh");
            check(cd_mm, cm, "  cd_mm");
            check(cd_ss, cs, "  cd_ss");
        end
    endtask

    initial begin
        $dumpfile("tb_market_status.vcd");
        $dumpvars(0, tb_market_status);

        //        day  time         state       countdown
        expect_at(0,  8, 29, 59,   CLOSED,      1,  0,  1);
        expect_at(0,  8, 30,  0,   OPENS_SOON,  1,  0,  0);
        expect_at(0,  9, 29, 59,   OPENS_SOON,  0,  0,  1);
        expect_at(0,  9, 30,  0,   OPEN,        6, 30,  0);
        expect_at(0, 14, 59, 59,   OPEN,        1,  0,  1);
        expect_at(0, 15,  0,  0,   CLOSING,     1,  0,  0);
        expect_at(0, 15, 59, 59,   CLOSING,     0,  0,  1);
        expect_at(0, 16,  0,  0,   CLOSED,     17, 30,  0);  // to Tuesday 9:30
        expect_at(4, 16,  0,  0,   CLOSED,     65, 30,  0);  // Friday -> Monday 9:30
        expect_at(5, 12,  0,  0,   CLOSED,     45, 30,  0);  // Saturday noon
        expect_at(6,  9,  0,  0,   CLOSED,     24, 30,  0);  // Sunday: never OPENS_SOON
        expect_at(6, 23,  0,  0,   CLOSED,     10, 30,  0);

        finish;
    end

endmodule
