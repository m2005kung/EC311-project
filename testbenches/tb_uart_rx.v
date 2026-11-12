`timescale 1ns / 1ps
// tb_uart_rx: sends bytes on the serial line and checks what comes out.

module tb_uart_rx;

    localparam CLK_FREQ     = 1_000_000;
    localparam BAUD         = 100_000;
    localparam CLKS_PER_BIT = CLK_FREQ / BAUD;  // 10 cycles for each bit

    reg        clk = 0;
    reg        rst = 1;
    reg        rx = 1;
    wire [7:0] data;
    wire       valid;

    always #5 clk = ~clk;

    uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) dut (
        .clk  (clk),
        .rst  (rst),
        .rx   (rx),
        .data (data),
        .valid(valid)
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

    // Record each received byte
    reg [7:0] last_byte;
    integer   byte_count = 0;
    always @(posedge clk) if (valid) begin
        last_byte  = data;
        byte_count = byte_count + 1;
    end

    // Send one byte: start bit, 8 data bits (LSB first), stop bit
    task send_byte(input [7:0] b);
        integer i;
        begin
            rx = 0; repeat (CLKS_PER_BIT) @(posedge clk);
            for (i = 0; i < 8; i = i + 1) begin
                rx = b[i]; repeat (CLKS_PER_BIT) @(posedge clk);
            end
            rx = 1; repeat (CLKS_PER_BIT) @(posedge clk);
        end
    endtask

    initial begin
        $dumpfile("tb_uart_rx.vcd");
        $dumpvars(0, tb_uart_rx);

        repeat (3) @(posedge clk);
        rst = 0;
        repeat (20) @(posedge clk);

        send_byte(8'hA5);
        repeat (5) @(posedge clk);
        check(byte_count, 1, "one byte received");
        check(last_byte, 8'hA5, "byte 0xA5");

        send_byte(8'h3C);
        repeat (5) @(posedge clk);
        check(last_byte, 8'h3C, "byte 0x3C");

        // Two bytes with no gap
        send_byte(8'h00);
        send_byte(8'hFF);
        repeat (5) @(posedge clk);
        check(byte_count, 4, "four bytes in total");
        check(last_byte, 8'hFF, "byte 0xFF");

        // A short low glitch on rx (less than half a bit) must not start a byte
        rx = 0; repeat (CLKS_PER_BIT / 2 - 2) @(posedge clk);
        rx = 1; repeat (CLKS_PER_BIT * 12) @(posedge clk);
        check(byte_count, 4, "glitch ignored");

        send_byte(8'h5A);
        repeat (5) @(posedge clk);
        check(byte_count, 5, "byte after the glitch");
        check(last_byte, 8'h5A, "byte 0x5A");

        finish;
    end

endmodule
