`timescale 1ns / 1ps

// Testbench for seven_seg.
// Checks that each digit gets its turn, the segments match the digit,
// and blanked digits stay off. Each digit is on for 8 clocks here.
module seven_seg_tb(
    );
    reg clk = 0, rst = 1;
    reg [31:0] digits = 32'h0012_3458;     // shows "  123458" (digits 7-6 blank)
    reg [7:0] dp_mask = 8'b0000_0100;      // decimal point on digit 2
    reg [7:0] blank_mask = 8'b1100_0000;
    wire [6:0] seg;
    wire dp;
    wire [7:0] an;

    // 8 clocks for each digit
    seven_seg #(.CLK_FREQ(8000), .REFRESH_FREQ(1000)) dut (
        .clk       (clk),
        .rst       (rst),
        .digits    (digits),
        .dp_mask   (dp_mask),
        .blank_mask(blank_mask),
        .seg       (seg),
        .dp        (dp),
        .an        (an)
    );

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

    task finish;
    begin
    if (errors == 0)
        $display("ALL TESTS PASSED");
    else
        $display("%0d TEST(S) FAILED", errors);
    $finish;
    end
    endtask

    // Remember what the display shows for each digit
    reg [6:0] seg_seen [0:7];
    reg [7:0] dp_seen;
    reg [7:0] an_seen;   // bit i = 1 if digit i was ever on
    integer bad_an = 0;
    integer i;

    always @(posedge clk) begin
        if (!rst) begin
            for (i = 0; i < 8; i = i + 1) begin
                if (an == ~(8'b1 << i)) begin
                    an_seen[i]  = 1'b1;
                    seg_seen[i] = seg;
                    dp_seen[i]  = ~dp;
                end
            end
            // More than one digit on at the same time is an error
            if (an != 8'hFF && (~an & (~an - 8'd1)) != 8'd0)
                bad_an = bad_an + 1;
        end
    end

    initial begin
    $dumpfile("seven_seg_tb.vcd");
    $dumpvars(0, seven_seg_tb);
    an_seen = 0;
    dp_seen = 0;

    // 1. Reset, then run three full rounds of all 8 digits
    repeat (3) @(posedge clk);
    rst = 0;
    repeat (8 * 8 * 3) @(posedge clk);

    // 2. Which digits were on
    check(an_seen, 8'b0011_1111, "digits 0-5 on, 6-7 blank");
    check(bad_an, 0, "only one digit on at a time");

    // 3. Segments, {g, f, e, d, c, b, a} active low
    check(seg_seen[0], 7'b0000000, "digit 0 shows 8");
    check(seg_seen[1], 7'b0010010, "digit 1 shows 5");
    check(seg_seen[5], 7'b1111001, "digit 5 shows 1");

    // 4. Decimal point
    check(dp_seen, 8'b0000_0100, "decimal point on digit 2 only");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
