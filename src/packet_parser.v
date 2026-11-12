`timescale 1ns / 1ps
// packet_parser: puts UART bytes together into packets from the host.
//
// Packet format (7 bytes). The host script in host/ must send the same format.
//   byte 0     0xA5  start marker
//   byte 1     type: 0x00, 0x01, 0x02 = price of index 0, 1, 2
//                    0x10             = time sync
//   bytes 2-5  payload, most significant byte first
//                price:     32-bit price in cents
//                time sync: hh, mm, ss, weekday (one byte each)
//   byte 6     checksum: XOR of bytes 1 to 5
//
// If the checksum or type is bad, drop the packet, pulse packet_error,
// and wait for the next 0xA5.
//
// Inputs:  byte_in, byte_valid   from uart_rx
// Outputs: price_valid  one-cycle pulse with price_index and price_cents
//          time_valid   one-cycle pulse with time_hh/mm/ss/weekday
//          packet_error one-cycle pulse when a packet is dropped

module packet_parser (
    input  wire        clk,
    input  wire        rst,
    input  wire [7:0]  byte_in,
    input  wire        byte_valid,
    output reg         price_valid,
    output reg  [1:0]  price_index,
    output reg  [31:0] price_cents,
    output reg         time_valid,
    output reg  [4:0]  time_hh,
    output reg  [5:0]  time_mm,
    output reg  [5:0]  time_ss,
    output reg  [2:0]  time_weekday,
    output reg         packet_error
);

    localparam START_BYTE   = 8'hA5;
    localparam TYPE_TIME    = 8'h10;
    localparam PACKET_BYTES = 7;

    reg [2:0]  byte_count;  // which byte of the packet comes next (0 = waiting for START_BYTE)
    reg [7:0]  pkt_type;
    reg [31:0] payload;
    reg [7:0]  checksum;

    // Time sync payload is {hh, mm, ss, weekday}; reject values out of range
    wire time_ok = (payload[31:24] < 8'd24) && (payload[23:16] < 8'd60) &&
                   (payload[15:8]  < 8'd60) && (payload[7:0]   < 8'd7);

    // Steps:
    //   1. Wait for START_BYTE. Then save the type, shift in the 4 payload
    //      bytes, and XOR each byte into checksum.
    //   2. On byte 6, compare the checksum. If good, pulse price_valid or
    //      time_valid and set the matching outputs. If bad, pulse packet_error.
    //   3. Not done: a timeout that resets byte_count if the bytes stop.
    //      A packet cut off by the host only costs one bad checksum.
    always @(posedge clk) begin
        if (rst) begin
            byte_count   <= 3'd0;
            pkt_type     <= 8'd0;
            payload      <= 32'd0;
            checksum     <= 8'd0;
            price_valid  <= 1'b0;
            price_index  <= 2'd0;
            price_cents  <= 32'd0;
            time_valid   <= 1'b0;
            time_hh      <= 5'd0;
            time_mm      <= 6'd0;
            time_ss      <= 6'd0;
            time_weekday <= 3'd0;
            packet_error <= 1'b0;
        end else begin
            price_valid  <= 1'b0;
            time_valid   <= 1'b0;
            packet_error <= 1'b0;
            if (byte_valid) begin
                case (byte_count)
                    3'd0: begin                             // wait for the start marker
                        if (byte_in == START_BYTE)
                            byte_count <= 3'd1;
                    end
                    3'd1: begin                             // type
                        pkt_type   <= byte_in;
                        checksum   <= byte_in;
                        byte_count <= 3'd2;
                    end
                    3'd2, 3'd3, 3'd4, 3'd5: begin           // payload, MSB first
                        payload    <= {payload[23:0], byte_in};
                        checksum   <= checksum ^ byte_in;
                        byte_count <= byte_count + 1'b1;
                    end
                    default: begin                          // byte 6: checksum
                        byte_count <= 3'd0;
                        if (byte_in != checksum)
                            packet_error <= 1'b1;
                        else if (pkt_type <= 8'h02) begin   // price of index 0, 1, 2
                            price_valid <= 1'b1;
                            price_index <= pkt_type[1:0];
                            price_cents <= payload;
                        end else if (pkt_type == TYPE_TIME && time_ok) begin
                            time_valid   <= 1'b1;
                            time_hh      <= payload[28:24];
                            time_mm      <= payload[21:16];
                            time_ss      <= payload[13:8];
                            time_weekday <= payload[2:0];
                        end else
                            packet_error <= 1'b1;           // unknown type or bad time
                    end
                endcase
            end
        end
    end

endmodule
