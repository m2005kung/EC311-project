`timescale 1ns / 1ps
// uart_rx: UART receiver, 8 data bits, no parity, 1 stop bit (8N1).
//
// Inputs:  rx     serial line from the host (idle high)
// Outputs: data   the received byte
//          valid  high for one clk cycle when data holds a new byte

module uart_rx #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD     = 115_200
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        valid
);

    localparam CLKS_PER_BIT = CLK_FREQ / BAUD;
    localparam CNT_W        = $clog2(CLKS_PER_BIT);

    // State machine states
    localparam S_IDLE  = 2'd0;  // wait for the falling edge of the start bit
    localparam S_START = 2'd1;  // wait half a bit, check that rx is still low
    localparam S_DATA  = 2'd2;  // sample 8 bits, LSB first, in the middle of each bit
    localparam S_STOP  = 2'd3;  // wait for the stop bit, then pulse valid

    reg [1:0]       rx_sync;    // two-flop synchronizer for rx
    reg [1:0]       state;
    reg [CNT_W-1:0] clk_count;
    reg [2:0]       bit_index;
    reg [7:0]       shift;

    wire rx_s = rx_sync[1];     // rx after the synchronizer

    // ---------- Receive state machine ----------
    always @(posedge clk) begin
        if (rst) begin
            rx_sync   <= 2'b11;
            state     <= S_IDLE;
            clk_count <= 0;
            bit_index <= 3'd0;
            shift     <= 8'd0;
            data      <= 8'd0;
            valid     <= 1'b0;
        end else begin
            rx_sync <= {rx_sync[0], rx};
            valid   <= 1'b0;
            case (state)
                S_IDLE: begin
                    clk_count <= 0;
                    if (!rx_s)                              // falling edge: start bit
                        state <= S_START;
                end
                S_START: begin
                    if (clk_count == CLKS_PER_BIT / 2 - 1) begin
                        clk_count <= 0;
                        bit_index <= 3'd0;
                        state     <= rx_s ? S_IDLE : S_DATA; // still high -> only a glitch
                    end else
                        clk_count <= clk_count + 1'b1;
                end
                S_DATA: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin  // middle of a data bit
                        clk_count <= 0;
                        shift     <= {rx_s, shift[7:1]};       // LSB arrives first
                        if (bit_index == 3'd7)
                            state <= S_STOP;
                        else
                            bit_index <= bit_index + 1'b1;
                    end else
                        clk_count <= clk_count + 1'b1;
                end
                S_STOP: begin
                    if (clk_count == CLKS_PER_BIT - 1) begin  // middle of the stop bit
                        clk_count <= 0;
                        state     <= S_IDLE;
                        if (rx_s) begin                        // good stop bit: keep the byte
                            data  <= shift;
                            valid <= 1'b1;
                        end                                    // bad stop bit: drop it
                    end else
                        clk_count <= clk_count + 1'b1;
                end
            endcase
        end
    end

endmodule
