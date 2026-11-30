`timescale 1ns / 1ps

// Typed orders from the USB keyboard, next to the trading switches.
//   B or S      start a buy or a sell
//   0 to 9      type the whole-dollar amount
//   Backspace   take back the last digit
//   Enter       send the order
//   Esc         cancel
// A digit that would go past MAX_DOLLARS is ignored, and so is Enter when
// the amount is 0. While typing, the switches can't trade.
// shown_dollars is the amount for the screen: the typed one, until a trading
// switch changes.
module order_entry #(
    parameter [13:0] MAX_DOLLARS = 14'd16383   // the most order_dollars can hold
    )(
    input             clk,
    input             rst,
    input             key_press,       // one clock pulse from keyboard
    input      [7:0]  key_code,        // which key
    input             sw_buy,          // from trade_controls
    input             sw_sell,
    input      [10:0] sw_dollars,
    output            buy,             // to portfolio, one clock pulse
    output            sell,
    output     [13:0] order_dollars,
    output reg        typing,          // 1 = an order is being typed
    output reg        typing_sell,     // 0 buy, 1 sell
    output     [13:0] shown_dollars,
    output            hold_index       // 1 = don't change the selected index
    );

    // Keyboard codes
    localparam KEY_B = 8'h32, KEY_S = 8'h1B, KEY_ENTER = 8'h5A,
               KEY_BACK = 8'h66, KEY_ESC = 8'h76;

    // Starting values at power-up
    reg [13:0] amount    = 0;    // the typed amount
    reg        kb_buy    = 0;
    reg        kb_sell   = 0;
    reg        show_kb   = 0;    // keep showing the typed amount after Enter
    reg [10:0] sw_prev   = 0;
    initial typing      = 0;
    initial typing_sell = 0;

    // Which digit the key is (10 = not a digit)
    reg [3:0] digit;
    always @(*) begin
        case (key_code)
            8'h45: digit = 0;
            8'h16: digit = 1;
            8'h1E: digit = 2;
            8'h26: digit = 3;
            8'h25: digit = 4;
            8'h2E: digit = 5;
            8'h36: digit = 6;
            8'h3D: digit = 7;
            8'h3E: digit = 8;
            8'h46: digit = 9;
            default: digit = 10;
        endcase
    end

    // The amount with one more digit, or one less
    wire [17:0] longer  = amount * 18'd10 + digit;

    // Dividing by 10 is a multiply by 6554 and a shift (exact up to 16383)
    wire [26:0] tenth   = amount * 27'd6554;
    wire [13:0] shorter = {3'b0, tenth[26:16]};

    wire kb_send = kb_buy | kb_sell;

    assign buy           = kb_buy  | (sw_buy  & ~typing & ~kb_send);
    assign sell          = kb_sell | (sw_sell & ~typing & ~kb_send);
    assign order_dollars = kb_send ? amount : {3'b0, sw_dollars};
    assign shown_dollars = (typing | show_kb) ? amount : {3'b0, sw_dollars};
    assign hold_index    = typing | kb_send;

    always @(posedge clk) begin
        kb_buy  <= 0;
        kb_sell <= 0;
        sw_prev <= sw_dollars;

        if (rst) begin
            typing      <= 0;
            typing_sell <= 0;
            amount      <= 0;
            show_kb     <= 0;
        end
        else begin
            // A trading switch was used: go back to the switch amount
            if (sw_dollars != sw_prev || sw_buy || sw_sell)
                show_kb <= 0;

            if (key_press && !typing) begin
                if (key_code == KEY_B || key_code == KEY_S) begin
                    typing      <= 1;
                    typing_sell <= (key_code == KEY_S);
                    amount      <= 0;
                    show_kb     <= 0;
                end
            end
            else if (key_press) begin
                if (key_code == KEY_ESC)
                    typing <= 0;
                else if (key_code == KEY_BACK)
                    amount <= shorter;
                else if (key_code == KEY_ENTER) begin
                    if (amount != 0) begin
                        kb_buy  <= ~typing_sell;
                        kb_sell <= typing_sell;
                        typing  <= 0;
                        show_kb <= 1;
                    end
                end
                else if (digit < 10 && longer <= MAX_DOLLARS)
                    amount <= longer[13:0];
            end
        end
    end

endmodule
