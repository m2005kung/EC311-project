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

    // TODO: write the state machine. Use rx_sync[1], not rx.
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
                S_IDLE:  ; // TODO
                S_START: ; // TODO
                S_DATA:  ; // TODO
                S_STOP:  ; // TODO
            endcase
        end
    end

endmodule
