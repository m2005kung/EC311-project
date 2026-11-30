`timescale 1ns / 1ps

module portfolio #(
    parameter [63:0] INITIAL_CASH_CENTS = 64'd1000000
    )(
    input clk, rst, market_open, buy, sell,
    input [1:0] stock,
    input [13:0] order_dollars,
    input [95:0] prices_flat,
    input [2:0] quote_valid,
    output reg [63:0] cash_cents,
    output [191:0] holdings_flat,
    output [191:0] position_cents_flat,
    output [65:0] total_cents,
    output reg [2:0] status
    );

    localparam READY = 3'd0, FILLED = 3'd1, UNAVAILABLE = 3'd2,
               NO_CASH = 3'd3, NO_SHARES = 3'd4, INVALID = 3'd5,
               PENDING = 3'd6;

    // Positions use 32 integer bits and 32 fractional bits per share.
    reg [63:0] shares [0:2];
    wire [31:0] price = prices_flat[32*stock +: 32];
    wire [20:0] order_cents = order_dollars * 21'd100;
    wire [52:0] numerator = {order_cents, 32'b0} + {22'b0, price[31:1]};
    wire valid_order = (buy ^ sell) && stock < 3 && order_dollars != 0;
    wire available = market_open && quote_valid[stock] && price != 0;
    wire start = status != PENDING && valid_order && available &&
                 (!buy || order_cents <= cash_cents);

    reg pending_buy;
    reg [1:0] pending_stock;
    reg [20:0] pending_cents;
    // The price when the order was sent. The sell check uses it too, so a new
    // quote in the middle of an order can't change what the order is worth.
    reg [31:0] pending_price;
    wire [52:0] order_shares;
    wire done;
    udiv #(.NUM_WIDTH(53)) u_order_divider (
        .clk(clk), .rst(rst), .start(start), .num(numerator), .den(price),
        .quotient(order_shares), .done(done)
    );

    wire [64:0] bought_shares = {1'b0, shares[pending_stock]} + order_shares;
    wire [64:0] sale_cash = {1'b0, cash_cents} + pending_cents;

    function [63:0] position_cents;
        input [63:0] position;
        input [31:0] quote;
        reg [95:0] value;
        begin
            value = position * quote + 96'd2147483648;
            position_cents = value[95:32];
        end
    endfunction

    wire [63:0] spy_value = position_cents(shares[0], prices_flat[31:0]);
    wire [63:0] qqq_value = position_cents(shares[1], prices_flat[63:32]);
    wire [63:0] dia_value = position_cents(shares[2], prices_flat[95:64]);
    // Value of the pending stock's position, for the sell check. The 64 x 32
    // multiply is too wide for one 10 ns clock, so it is split over pipeline
    // registers (Vivado puts them inside the DSPs). It is ready long before
    // the divider finishes (54 clocks).
    reg [63:0] check_shares = 0;
    reg [31:0] check_price  = 0;
    reg [95:0] check_p1 = 0, check_p2 = 0, check_p3 = 0;
    always @(posedge clk) begin
        check_shares <= shares[pending_stock];
        check_price  <= pending_price;
        check_p1     <= check_shares * check_price;
        check_p2     <= check_p1;
        check_p3     <= check_p2 + 96'd2147483648;   // round to the nearest cent
    end
    wire sufficient_position = pending_cents <= check_p3[95:32];

    assign holdings_flat = {shares[2], shares[1], shares[0]};
    assign position_cents_flat = {dia_value, qqq_value, spy_value};
    assign total_cents = {2'b0, cash_cents} + {2'b0, spy_value}
                       + {2'b0, qqq_value} + {2'b0, dia_value};

    always @(posedge clk) begin
        if (rst) begin
            cash_cents <= INITIAL_CASH_CENTS;
            shares[0] <= 0;
            shares[1] <= 0;
            shares[2] <= 0;
            pending_buy <= 0;
            pending_stock <= 0;
            pending_cents <= 0;
            pending_price <= 0;
            status <= READY;
        end else if (status == PENDING) begin
            if (done) begin
                if (pending_buy) begin
                    if (bought_shares[64])
                        status <= INVALID;
                    else begin
                        cash_cents <= cash_cents - pending_cents;
                        shares[pending_stock] <= bought_shares[63:0];
                        status <= FILLED;
                    end
                end else if (!sufficient_position)
                    status <= NO_SHARES;
                else if (sale_cash[64])
                    status <= INVALID;
                else begin
                    cash_cents <= sale_cash[63:0];
                    // A sale of the rounded cent value can exceed the position
                    // by a few fractional units.
                    shares[pending_stock] <= order_shares >= shares[pending_stock] ?
                                             64'd0 : shares[pending_stock] - order_shares;
                    status <= FILLED;
                end
            end
        end else if (buy || sell) begin
            if (!valid_order)
                status <= INVALID;
            else if (!available)
                status <= UNAVAILABLE;
            else if (!start)
                status <= NO_CASH;
            else begin
                pending_buy <= buy;
                pending_stock <= stock;
                pending_cents <= order_cents;
                pending_price <= price;
                status <= PENDING;
            end
        end
    end
endmodule
