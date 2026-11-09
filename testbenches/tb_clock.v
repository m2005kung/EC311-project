`timescale 1ns / 1ps
// tb_clock: counting, rollover at midnight, and time sync.

module tb_clock;

    reg        clk = 0;
    reg        rst = 1;
    reg        sec_tick = 0;
    reg        set_valid = 0;
    reg  [4:0] set_hh = 0;
    reg  [5:0] set_mm = 0;
    reg  [5:0] set_ss = 0;
    reg  [2:0] set_weekday = 0;
    wire [4:0] hh;
    wire [5:0] mm;
    wire [5:0] ss;
    wire [2:0] weekday;

    always #5 clk = ~clk;

    clock dut (
        .clk        (clk),
        .rst        (rst),
        .sec_tick   (sec_tick),
        .set_valid  (set_valid),
        .set_hh     (set_hh),
        .set_mm     (set_mm),
        .set_ss     (set_ss),
        .set_weekday(set_weekday),
        .hh         (hh),
        .mm         (mm),
        .ss         (ss),
        .weekday    (weekday)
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

    task tick;
        begin
            sec_tick = 1; @(posedge clk); #1;
            sec_tick = 0; @(posedge clk); #1;
        end
    endtask

    task set_time(input [4:0] h, input [5:0] m, input [5:0] s, input [2:0] d);
        begin
            set_hh = h; set_mm = m; set_ss = s; set_weekday = d;
            set_valid = 1; @(posedge clk); #1;
            set_valid = 0;
        end
    endtask

    initial begin
        $dumpfile("tb_clock.vcd");
        $dumpvars(0, tb_clock);

        repeat (3) @(posedge clk);
        rst = 0;
        #1;
        check(hh, 9,  "reset hh");
        check(mm, 29, "reset mm");
        check(ss, 50, "reset ss");

        set_time(9, 29, 59, 0);
        check(ss, 59, "time sync loads ss");
        tick;
        check(hh, 9,  "9:29:59 + 1 s -> hh 9");
        check(mm, 30, "9:29:59 + 1 s -> mm 30");
        check(ss, 0,  "9:29:59 + 1 s -> ss 0");

        // Friday 23:59:59 -> Saturday 00:00:00
        set_time(23, 59, 59, 4);
        tick;
        check(hh, 0, "midnight hh");
        check(mm, 0, "midnight mm");
        check(ss, 0, "midnight ss");
        check(weekday, 5, "Friday -> Saturday");

        // Sunday -> Monday
        set_time(23, 59, 59, 6);
        tick;
        check(weekday, 0, "Sunday -> Monday");

        finish;
    end

endmodule
