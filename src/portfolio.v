`timescale 1ns / 1ps

module portfolio #(
    parameter [63:0] INITIAL_CASH_CENTS = 64'd1000000
    )(
    input clk, rst, market_open, buy, sell,
    input [1:0] stock,
    input [10:0] quantity,
    input [95:0] prices_flat,
    input [2:0] quote_valid,
    output reg [63:0] cash_cents,
    output [95:0] holdings_flat,
    output [65:0] total_cents,
    output reg [2:0] status
    );

    localparam READY = 3'd0, FILLED = 3'd1, UNAVAILABLE = 3'd2,
               NO_CASH = 3'd3, NO_SHARES = 3'd4, INVALID = 3'd5;

    reg [31:0] shares [0:2];
    wire [31:0] price = prices_flat[32*stock +: 32];
    wire [63:0] order_value = quantity * price;
    wire [32:0] bought_shares = {1'b0, shares[stock]} + {22'b0, quantity};
    wire [64:0] sale_cash = {1'b0, cash_cents} + {1'b0, order_value};

    wire [63:0] spy_value = shares[0] * prices_flat[31:0];
    wire [63:0] qqq_value = shares[1] * prices_flat[63:32];
    wire [63:0] dia_value = shares[2] * prices_flat[95:64];
    assign holdings_flat = {shares[2], shares[1], shares[0]};
    assign total_cents = {2'b0, cash_cents} + {2'b0, spy_value}
                       + {2'b0, qqq_value} + {2'b0, dia_value};

    always @(posedge clk) begin
        if (rst) begin
            cash_cents <= INITIAL_CASH_CENTS;
            shares[0] <= 0;
            shares[1] <= 0;
            shares[2] <= 0;
            status <= READY;
        end else if (buy || sell) begin
            if ((buy && sell) || stock == 2'd3 || quantity == 0)
                status <= INVALID;
            else if (!market_open || !quote_valid[stock] || price == 0)
                status <= UNAVAILABLE;
            else if (buy) begin
                if (order_value > cash_cents)
                    status <= NO_CASH;
                else if (bought_shares[32])
                    status <= INVALID;
                else begin
                    cash_cents <= cash_cents - order_value;
                    shares[stock] <= bought_shares[31:0];
                    status <= FILLED;
                end
            end else begin
                if (quantity > shares[stock])
                    status <= NO_SHARES;
                else if (sale_cash[64])
                    status <= INVALID;
                else begin
                    cash_cents <= sale_cash[63:0];
                    shares[stock] <= shares[stock] - quantity;
                    status <= FILLED;
                end
            end
        end
    end
endmodule
