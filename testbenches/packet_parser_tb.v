`timescale 1ns / 1ps

// Testbench for packet_parser.
// Checks a good price packet, a good time packet, a bad checksum,
// and finding the start again after junk bytes.
module packet_parser_tb(
    );
    reg clk = 0, rst = 1, byte_valid = 0;
    reg [7:0] byte_in = 0;
    wire price_valid, time_valid, packet_error;
    wire [1:0] price_index;
    wire [31:0] price_cents;
    wire [4:0] time_hh;
    wire [5:0] time_mm, time_ss;
    wire [2:0] time_weekday;

    packet_parser pp0(
        .clk         (clk),
        .rst         (rst),
        .byte_in     (byte_in),
        .byte_valid  (byte_valid),
        .price_valid (price_valid),
        .price_index (price_index),
        .price_cents (price_cents),
        .time_valid  (time_valid),
        .time_hh     (time_hh),
        .time_mm     (time_mm),
        .time_ss     (time_ss),
        .time_weekday(time_weekday),
        .packet_error(packet_error)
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

    // Count the output pulses
    integer price_count = 0;
    integer time_count  = 0;
    integer error_count = 0;
    always @(posedge clk) begin
        if (price_valid)  price_count = price_count + 1;
        if (time_valid)   time_count  = time_count + 1;
        if (packet_error) error_count = error_count + 1;
    end

    // Send one byte, like uart_rx does
    task send(input [7:0] b);
    begin
    byte_in = b; byte_valid = 1; @(posedge clk); #1;
    byte_valid = 0; repeat (3) @(posedge clk); #1;
    end
    endtask

    // Send a full packet with the right checksum
    task send_packet(input [7:0] pkt_type, input [31:0] payload);
    begin
    send(8'hA5);
    send(pkt_type);
    send(payload[31:24]);
    send(payload[23:16]);
    send(payload[15:8]);
    send(payload[7:0]);
    send(pkt_type ^ payload[31:24] ^ payload[23:16] ^ payload[15:8] ^ payload[7:0]);
    end
    endtask

    initial begin
    $dumpfile("packet_parser_tb.vcd");
    $dumpvars(0, packet_parser_tb);

    repeat (3) @(posedge clk);
    rst = 0;

    // 1. Price packet: NASDAQ at $20,000.00 = 2,000,000 cents
    send_packet(8'h01, 32'd2_000_000);
    check(price_count, 1, "price packet accepted");
    check(price_index, 1, "price index");
    check(price_cents, 2_000_000, "price cents");

    // 2. Time sync: Monday 09:30:05
    send_packet(8'h10, {8'd9, 8'd30, 8'd5, 8'd0});
    check(time_count, 1, "time packet accepted");
    check(time_hh, 9, "time hh");
    check(time_mm, 30, "time mm");
    check(time_ss, 5, "time ss");
    check(time_weekday, 0, "time weekday");

    // 3. Bad checksum
    send(8'hA5); send(8'h00); send(8'h00); send(8'h00); send(8'h00); send(8'h01);
    send(8'hEE);
    check(error_count, 1, "bad checksum -> packet_error");
    check(price_count, 1, "bad packet not used");

    // 4. Junk bytes, then a good packet: the parser must find the start again
    send(8'h12); send(8'h34);
    send_packet(8'h02, 32'd4_500_000);
    check(price_count, 2, "resync after junk");
    check(price_index, 2, "price index after resync");
    check(price_cents, 4_500_000, "price cents after resync");

    finish;
    end

    always #5 clk = ~clk;   // 100 MHz
endmodule
