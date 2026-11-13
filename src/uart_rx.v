`timescale 1ns / 1ps

// UART receiver: 8 data bits, no parity, 1 stop bit (8N1).
// rx is the serial line from the host (idle high).
// valid is high for one clock when data holds a new byte.
module uart_rx #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD     = 115_200
    )(
    input            clk,
    input            rst,
    input            rx,       // serial line, idle high
    output reg [7:0] data,     // the received byte
    output reg       valid     // one clock pulse with each new byte
    );

    localparam CLKS_PER_BIT = CLK_FREQ / BAUD;
    localparam CNT_W        = $clog2(CLKS_PER_BIT);   // counter width

    // States
    localparam S_IDLE  = 2'd0;   // wait for the falling edge of the start bit
    localparam S_START = 2'd1;   // wait half a bit, check that rx is still low
    localparam S_DATA  = 2'd2;   // read 8 bits, LSB first, in the middle of each bit
    localparam S_STOP  = 2'd3;   // wait for the stop bit, then pulse valid

    // Starting values at power-up
    reg [1:0]       rx_sync   = 2'b11;    // two flip-flops to sync rx to the clock
    reg [1:0]       state     = S_IDLE;
    reg [CNT_W-1:0] clk_count = 0;
    reg [2:0]       bit_index = 3'd0;
    reg [7:0]       shift     = 8'd0;
    initial data  = 8'd0;
    initial valid = 1'b0;

    wire rx_s = rx_sync[1];   // rx after the sync flip-flops

    // Receive state machine
    always @(posedge clk) begin
        if (rst) begin
            rx_sync   <= 2'b11;
            state     <= S_IDLE;
            clk_count <= 0;
            bit_index <= 3'd0;
            shift     <= 8'd0;
            data      <= 8'd0;
            valid     <= 1'b0;
        end
        else begin
            rx_sync <= {rx_sync[0], rx};
            valid   <= 1'b0;
            case (state)
                // A low on rx is the start bit
                S_IDLE: begin
                    clk_count <= 0;
                    if (!rx_s)
                        state <= S_START;
                end

                // Half a bit later, rx should still be low. If it went high it was only a glitch.
                S_START: begin
                    if (clk_count == CLKS_PER_BIT / 2 - 1) begin
                        clk_count <= 0;
                        bit_index <= 3'd0;
                        state     <= rx_s ? S_IDLE : S_DATA;
                    end
                    else
                        clk_count <= clk_count + 1'b1;
                end

                // Read each data bit in its middle. The LSB comes first.
                S_DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;
                        shift     <= {rx_s, shift[7:1]};
                        if (bit_index == 3'd7)
                            state <= S_STOP;
                        else
                            bit_index <= bit_index + 1'b1;
                    end
                    else
                        clk_count <= clk_count + 1'b1;
                end

                // In the middle of the stop bit, keep the byte if the stop bit is high.
                // A bad (low) stop bit drops the byte.
                S_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin
                        clk_count <= 0;
                        state     <= S_IDLE;
                        if (rx_s) begin
                            data  <= shift;
                            valid <= 1'b1;
                        end
                    end
                    else
                        clk_count <= clk_count + 1'b1;
                end
            endcase
        end
    end

endmodule
