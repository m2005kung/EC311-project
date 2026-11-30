`timescale 1ns / 1ps

// Testbench for keyboard.
// Sends key codes the way a keyboard does and checks sel_index.
// CLK_FREQ is 1 MHz here, so the 1 ms timeout is 1,000 clocks.
module keyboard_tb(
    );
    reg clk = 0, rst = 1;
    reg ps2_clk = 1, ps2_data = 1;
    wire [1:0] sel_index;
    wire range_prev, range_next, key_press;
    reg typing = 0;

    wire [7:0] last_code;
    keyboard #(1_000_000) kb0(clk, rst, ps2_clk, ps2_data, typing, sel_index, range_prev, range_next, key_press, last_code);

    // Count the arrow pulses
    integer n_prev = 0, n_next = 0, n_key = 0;
    always @(posedge clk) begin
        if (range_prev) n_prev = n_prev + 1;
        if (range_next) n_next = n_next + 1;
        if (key_press)  n_key  = n_key + 1;
    end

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

    // One bit: set the data while the clock is high, then the clock falls
    task send_bit(input b);
    begin
    ps2_data = b;
    repeat (20) @(posedge clk);
    ps2_clk = 0;
    repeat (20) @(posedge clk);
    ps2_clk = 1;
    end
    endtask

    // One code: start, 8 bits lowest first, odd parity, stop.
    // bad_parity = 1 sends the wrong parity bit.
    task send_code(input [7:0] code);
    begin
    send_frame(code, 0);
    end
    endtask

    task send_frame(input [7:0] code, input bad_parity);
    integer k;
    begin
    send_bit(0);
    for (k = 0; k < 8; k = k + 1) send_bit(code[k]);
    send_bit(~^code ^ bad_parity);
    send_bit(1);
    repeat (50) @(posedge clk);
    end
    endtask

    initial begin
    $dumpfile("keyboard_tb.vcd");
    $dumpvars(0, keyboard_tb);
    repeat (3) @(posedge clk);
    rst = 0;
    repeat (10) @(posedge clk);

    // 1. Starts on SPY
    check(sel_index, 0, "starts on SPY");

    // 2. Press and let go of 2: QQQ
    send_code(8'h1E);
    check(sel_index, 1, "key 2 -> QQQ");
    send_code(8'hF0); send_code(8'h1E);
    check(sel_index, 1, "letting go of 2 keeps QQQ");

    // 3. Key 3: DIA
    send_code(8'h26);
    check(sel_index, 2, "key 3 -> DIA");

    // 4. Other keys do nothing (A = 1C, keyboard plugged in = AA)
    send_code(8'h1C);
    send_code(8'hAA);
    check(sel_index, 2, "other keys ignored");

    // 5. Key 1: back to SPY
    send_code(8'h16);
    check(sel_index, 0, "key 1 -> SPY");

    // 6. A code with bad parity is ignored
    send_frame(8'h26, 1);
    check(sel_index, 0, "bad parity ignored");

    // 7. A code cut off after 4 bits, then quiet: the next key still works
    send_bit(0); send_bit(1); send_bit(1); send_bit(1);
    ps2_data = 1;
    repeat (1500) @(posedge clk);
    send_code(8'h26);
    check(sel_index, 2, "key works after a cut-off code");

    // 8. Right arrow (E0 74) and its release (E0 F0 74): one step
    send_code(8'hE0); send_code(8'h74);
    send_code(8'hE0); send_code(8'hF0); send_code(8'h74);
    check(n_next, 1, "right arrow once");
    // 9. Left arrow held: the press repeats
    send_code(8'hE0); send_code(8'h6B);
    send_code(8'hE0); send_code(8'h6B);
    send_code(8'hE0); send_code(8'hF0); send_code(8'h6B);
    check(n_prev, 2, "left arrow twice");
    // 10. 74 without E0 also steps (the board may drop the E0)
    send_code(8'h74); send_code(8'hF0); send_code(8'h74);
    check(n_next, 2, "right arrow without E0");
    check(last_code, 8'h74, "last code on the LEDs");
    check(sel_index, 2, "arrows don't change the index");

    // 11. Typing: key 1 gives a key press but doesn't pick the chart
    typing = 1; n_key = 0;
    send_code(8'h16);
    check(n_key, 1, "key press while typing");
    check(sel_index, 2, "typing 1 keeps DIA");
    send_code(8'hF0); send_code(8'h16);
    check(n_key, 1, "letting go is not a key press");
    send_code(8'hE0); send_code(8'h5A);
    check(n_key, 2, "keypad Enter is a key press");
    send_code(8'hE0); send_code(8'h71);
    check(n_key, 2, "other E0 keys are not");
    typing = 0;

    // 12. Reset goes back to SPY
    @(posedge clk) rst = 1;
    @(posedge clk) rst = 0;
    @(posedge clk);
    check(sel_index, 0, "reset -> SPY");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
