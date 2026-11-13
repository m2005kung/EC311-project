`timescale 1ns/1ps
// Serial-terminal keyboard: ANSI arrow keys + Enter + Esc + digits.
// This is NOT a USB-HID interface. Use the board's USB-UART terminal.
// A frame starts with ESC '[' followed by A/B/C/D for directional keys.
// Keyboard control is only enabled with SW15, isolating it from binary market packets.
module v11_keyboard(
 input clk, input rst, input enable,
 input [7:0] rx_byte, input rx_valid,
 output reg [3:0] focus,
 output reg [1:0] index_sel,
 output reg [2:0] range_sel,
 output reg line_mode,
 output reg modal,
 output reg sell_mode,
 output reg dollars_mode,
 output reg [15:0] quantity
);
 reg [1:0] esc_state;
 // focus 0-2 indexes, 3-7 ranges, 8 line, 9 candles, 10 buy, 11 sell.
 initial begin focus=0;index_sel=0;range_sel=4;line_mode=0;
 modal=0;sell_mode=0;dollars_mode=0;quantity=1;esc_state=0;end
 always @(posedge clk) begin
  if(rst) begin
   focus<=0;index_sel<=0;range_sel<=4;line_mode<=0;
   modal<=0;sell_mode<=0;dollars_mode<=0;quantity<=1;esc_state<=0;
  end else if(enable && rx_valid) begin
   if(rx_byte==8'h1b) esc_state<=1;
   else if(esc_state==1) begin
    esc_state<= (rx_byte==8'h5b)?2:0;
    if(rx_byte!=8'h5b && modal) modal<=0;
   end else if(esc_state==2) begin
    esc_state<=0;
    if(rx_byte=="C" || rx_byte=="B") begin
     if(!modal) focus <= (focus==11)?0:focus+1'b1;
     else dollars_mode <= !dollars_mode;
    end else if(rx_byte=="D" || rx_byte=="A") begin
     if(!modal) focus <= (focus==0)?11:focus-1'b1;
     else dollars_mode <= !dollars_mode;
    end
   end else begin
    if(rx_byte==8'h0d || rx_byte==8'h0a) begin
     if(modal) modal<=0; // UI only: no fake executions.
     else if(focus<3) index_sel<=focus[1:0];
     else if(focus<8) range_sel<=focus-3;
     else if(focus==8) line_mode<=1;
     else if(focus==9) line_mode<=0;
     else if(focus==10 || focus==11) begin
      sell_mode<=(focus==11);modal<=1;quantity<=1;dollars_mode<=0;
     end
    end else if(modal) begin
     if(rx_byte>="0" && rx_byte<="9") begin
      if(quantity<16'd999) quantity<=quantity*10 + (rx_byte-"0");
     end else if(rx_byte==8'h7f || rx_byte==8'h08) quantity<=quantity/10;
     else if(rx_byte=="h" || rx_byte=="H") dollars_mode<=0;
     else if(rx_byte=="d" || rx_byte=="D") dollars_mode<=1;
    end
   end
  end
 end
endmodule
