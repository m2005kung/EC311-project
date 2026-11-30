`timescale 1ns/1ps
// EC311 V11 appearance renderer, 640x480 RGB444 (Rad's design).
// Fixed graphical elements are sampled from the V11 HTML and stored in a
// palette-indexed block ROM, preserving borders, typography, and spacing.
// Clock, market status, prices, the account cards, the holdings table, and
// the order line are drawn on top from live data. The price line itself is
// drawn by chart_view in top (x 20-409, y 219-387). The price labels on the
// right of the chart come from chart_view's scale, and the change since the
// open (+2.41 (+0.40%)) comes from day_change.
// ROM is 307200 bytes (~2.46 Mbits), intended for Nexys A7-100T block RAM.
module v11_dashboard(
 input clk, input rst, input pixel_tick, input video_on,
 input [9:0] x,y, input hsync_in,vsync_in,
 input [4:0] hh, input [5:0] mm,ss,
 input [1:0] market_state, input [6:0] cd_hh,
 input [5:0] cd_mm,cd_ss,
 input [95:0] prices_flat,
 input [2:0] price_seen,
 input [1:0] selected,
 input [2:0] range_sel,
 input line_mode,
 input [3:0] focus,
 input keyboard_enabled,
 input modal,sell_mode,dollars_mode,
 input [15:0] quantity,
 // Live account from portfolio (cents), shares, and the last order
 input [31:0] cash,
 input [31:0] total,
 input [191:0] holdings_flat, position_cents_flat,
 input [13:0] order_dollars,
 input typing, typing_sell,      // an order is being typed on the keyboard
 input [2:0] order_status,
 // Chart time range (range_sel: 0 1m, 1 5m, 2 30m, 3 1h, 4 5h, 5 1D) and
 // the five times under the chart from chart_view: {hh5, mm6, ss6} each
 input [84:0] chart_labels,
 input label_secs,
 // Price scale of the chart (cents at the top and bottom grid lines)
 input [31:0] axis_hi, axis_lo,
 input axis_has,
 // Change since the open, from day_change
 input [2:0] has_open, chg_down,
 input [71:0] chg_cents_flat,
 input [47:0] chg_bp_flat,
 output reg [11:0] rgb,
 output reg hs,vs
);
 localparam [11:0] BG=12'h111, WHITE=12'hfef, MUTED=12'h9aa,
  GREEN=12'h2c9, RED=12'hf67, BORDER=12'h445, BLUE=12'h364,
  SELECT_BG=12'h343, PANEL=12'h1b2;
 reg [7:0] fb [0:307199];
 reg [7:0] fb_q;
 initial $readmemh("v11_frame.mem",fb);
 wire [18:0] fb_addr = video_on ? (({9'b0,y}<<9)+({9'b0,y}<<7))+x : 19'd0;
 always @(posedge clk) fb_q <= fb[fb_addr];
function [11:0] palette_rgb;
 input [7:0] idx;
 begin case(idx)
8'd0: palette_rgb=12'heee;
8'd1: palette_rgb=12'heee;
8'd2: palette_rgb=12'heee;
8'd3: palette_rgb=12'heee;
8'd4: palette_rgb=12'hdde;
8'd5: palette_rgb=12'hddd;
8'd6: palette_rgb=12'hccc;
8'd7: palette_rgb=12'hbbb;
8'd8: palette_rgb=12'haab;
8'd9: palette_rgb=12'h9aa;
8'd10: palette_rgb=12'h99a;
8'd11: palette_rgb=12'h899;
8'd12: palette_rgb=12'h899;
8'd13: palette_rgb=12'h899;
8'd14: palette_rgb=12'h889;
8'd15: palette_rgb=12'h889;
8'd16: palette_rgb=12'h888;
8'd17: palette_rgb=12'h789;
8'd18: palette_rgb=12'h789;
8'd19: palette_rgb=12'h788;
8'd20: palette_rgb=12'h778;
8'd21: palette_rgb=12'h778;
8'd22: palette_rgb=12'h778;
8'd23: palette_rgb=12'h678;
8'd24: palette_rgb=12'h777;
8'd25: palette_rgb=12'h677;
8'd26: palette_rgb=12'h677;
8'd27: palette_rgb=12'h677;
8'd28: palette_rgb=12'h667;
8'd29: palette_rgb=12'h667;
8'd30: palette_rgb=12'h667;
8'd31: palette_rgb=12'h666;
8'd32: palette_rgb=12'h567;
8'd33: palette_rgb=12'h566;
8'd34: palette_rgb=12'h566;
8'd35: palette_rgb=12'h566;
8'd36: palette_rgb=12'h556;
8'd37: palette_rgb=12'h555;
8'd38: palette_rgb=12'h455;
8'd39: palette_rgb=12'h455;
8'd40: palette_rgb=12'h455;
8'd41: palette_rgb=12'h445;
8'd42: palette_rgb=12'h445;
8'd43: palette_rgb=12'h445;
8'd44: palette_rgb=12'h445;
8'd45: palette_rgb=12'h445;
8'd46: palette_rgb=12'h445;
8'd47: palette_rgb=12'h444;
8'd48: palette_rgb=12'h344;
8'd49: palette_rgb=12'h344;
8'd50: palette_rgb=12'h334;
8'd51: palette_rgb=12'h334;
8'd52: palette_rgb=12'h334;
8'd53: palette_rgb=12'h333;
8'd54: palette_rgb=12'h333;
8'd55: palette_rgb=12'h333;
8'd56: palette_rgb=12'h333;
8'd57: palette_rgb=12'h233;
8'd58: palette_rgb=12'h233;
8'd59: palette_rgb=12'h233;
8'd60: palette_rgb=12'h233;
8'd61: palette_rgb=12'h233;
8'd62: palette_rgb=12'h233;
8'd63: palette_rgb=12'h233;
8'd64: palette_rgb=12'h223;
8'd65: palette_rgb=12'h223;
8'd66: palette_rgb=12'h223;
8'd67: palette_rgb=12'h223;
8'd68: palette_rgb=12'h223;
8'd69: palette_rgb=12'h223;
8'd70: palette_rgb=12'h223;
8'd71: palette_rgb=12'h223;
8'd72: palette_rgb=12'h223;
8'd73: palette_rgb=12'h223;
8'd74: palette_rgb=12'h222;
8'd75: palette_rgb=12'h223;
8'd76: palette_rgb=12'h222;
8'd77: palette_rgb=12'h222;
8'd78: palette_rgb=12'h222;
8'd79: palette_rgb=12'h222;
8'd80: palette_rgb=12'h122;
8'd81: palette_rgb=12'h122;
8'd82: palette_rgb=12'h112;
8'd83: palette_rgb=12'h112;
8'd84: palette_rgb=12'h112;
8'd85: palette_rgb=12'h112;
8'd86: palette_rgb=12'h112;
8'd87: palette_rgb=12'h111;
8'd88: palette_rgb=12'h111;
8'd89: palette_rgb=12'h111;
8'd90: palette_rgb=12'h111;
8'd91: palette_rgb=12'h111;
8'd92: palette_rgb=12'h111;
8'd93: palette_rgb=12'h111;
8'd94: palette_rgb=12'h111;
8'd95: palette_rgb=12'h111;
default: palette_rgb=12'h111;
endcase end endfunction


 wire inside_chart=(x>=20 && x<=451 && y>=216 && y<=395);
 // Faint dashed grid (as in the V11 design) and a solid base line, so the
 // price line stands out
 wire base=inside_chart && y==387;
 wire grid=inside_chart && (base ||
  ((y==219 || y==261 || y==303 || y==345) && x[2]==0) ||
  ((x==117 || x==215 || x==312 || x==410) && y[2]==0));

 // The existing bin-to-BCD conversion is also used elsewhere in the project.
 wire [39:0] d0,d1,d2;
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) b0(.bin(prices_flat[31:0]),.bcd(d0));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) b1(.bin(prices_flat[63:32]),.bcd(d1));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) b2(.bin(prices_flat[95:64]),.bcd(d2));
 wire [39:0] dsel=(selected==0)?d0:(selected==1)?d1:d2;

 // Account cards and holdings, from portfolio
 wire [31:0] invested = (total > cash) ? total - cash : 32'd0;
 wire [39:0] cash_d, total_d, inv_d, v0_d, v1_d, v2_d;
 wire [39:0] s0_d, s1_d, s2_d;
 wire [19:0] q_d;
 // Show two decimal places for positions below 100 shares.
 wire [63:0] shares0 = holdings_flat[63:0];
 wire [63:0] shares1 = holdings_flat[127:64];
 wire [63:0] shares2 = holdings_flat[191:128];
 wire [79:0] hundredths0 = shares0 * 80'd100 + 80'd2147483648;
 wire [79:0] hundredths1 = shares1 * 80'd100 + 80'd2147483648;
 wire [79:0] hundredths2 = shares2 * 80'd100 + 80'd2147483648;
 wire fraction0 = hundredths0[79:32] < 10000;
 wire fraction1 = hundredths1[79:32] < 10000;
 wire fraction2 = hundredths2[79:32] < 10000;
 wire [31:0] display0 = fraction0 ? hundredths0[63:32] : shares0[63:32];
 wire [31:0] display1 = fraction1 ? hundredths1[63:32] : shares1[63:32];
 wire [31:0] display2 = fraction2 ? hundredths2[63:32] : shares2[63:32];
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bc(.bin(cash),.bcd(cash_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bt(.bin(total),.bcd(total_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bi(.bin(invested),.bcd(inv_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bv0(.bin(position_cents_flat[0 +: 32]),.bcd(v0_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bv1(.bin(position_cents_flat[64 +: 32]),.bcd(v1_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bv2(.bin(position_cents_flat[128 +: 32]),.bcd(v2_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bs0(.bin(display0),.bcd(s0_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bs1(.bin(display1),.bcd(s1_d));
 bin_to_bcd #(.BIN_W(32),.DIGITS(10)) bs2(.bin(display2),.bcd(s2_d));
 bin_to_bcd #(.BIN_W(16),.DIGITS(5)) bq(.bin({2'b0,order_dollars}),.bcd(q_d));

 // Change since the open: percent for each index, dollars for the selected one
 wire [19:0] p0_d,p1_d,p2_d;
 wire [31:0] cd_d;
 bin_to_bcd #(.BIN_W(16),.DIGITS(5)) bp0(.bin(chg_bp_flat[15:0]),.bcd(p0_d));
 bin_to_bcd #(.BIN_W(16),.DIGITS(5)) bp1(.bin(chg_bp_flat[31:16]),.bcd(p1_d));
 bin_to_bcd #(.BIN_W(16),.DIGITS(5)) bp2(.bin(chg_bp_flat[47:32]),.bcd(p2_d));
 bin_to_bcd #(.BIN_W(24),.DIGITS(8)) bcs(.bin(chg_cents_flat[24*selected+:24]),.bcd(cd_d));
 wire [19:0] psel_d=(selected==0)?p0_d:(selected==1)?p1_d:p2_d;

 // Price labels on the right of the chart: one per grid line, top to bottom
 // hi, 3/4, 1/2, 1/4, lo. ak picks the label from the pixel row.
 wire [31:0] aq=(axis_hi-axis_lo)>>2;
 wire [2:0] ak=(y<240)?0:(y<282)?1:(y<324)?2:(y<366)?3:4;
 wire [31:0] aval=(ak==4)?axis_lo:axis_hi-aq*ak;
 wire [27:0] ax_d;
 bin_to_bcd #(.BIN_W(20),.DIGITS(7)) bax(.bin(aval[19:0]),.bcd(ax_d));

 // Money like "$12,345.67". pos counts from the right (0 = last cents digit).
 function [7:0] money_at;
 input [39:0] d; input [3:0] pos;
 reg [3:0] left;
 begin
  if      (d[39:36]!=0) left=12;
  else if (d[35:32]!=0) left=11;
  else if (d[31:28]!=0) left=9;
  else if (d[27:24]!=0) left=8;
  else if (d[23:20]!=0) left=7;
  else if (d[19:16]!=0) left=5;
  else if (d[15:12]!=0) left=4;
  else left=3;
  if (pos>left+1) money_at=" ";
  else if (pos==left+1) money_at="$";
  else case(pos)
   0:money_at=8'd48+d[3:0];   1:money_at=8'd48+d[7:4];   2:money_at=".";
   3:money_at=8'd48+d[11:8];  4:money_at=8'd48+d[15:12]; 5:money_at=8'd48+d[19:16];
   6:money_at=",";            7:money_at=8'd48+d[23:20]; 8:money_at=8'd48+d[27:24];
   9:money_at=8'd48+d[31:28]; 10:money_at=",";           11:money_at=8'd48+d[35:32];
   default:money_at=8'd48+d[39:36];
  endcase
 end endfunction

 // The same money, left-aligned: character i from the left
 function [7:0] money_left;
 input [39:0] d; input [5:0] i;
 reg [3:0] lead;
 begin
  if      (d[39:36]!=0) lead=13;
  else if (d[35:32]!=0) lead=12;
  else if (d[31:28]!=0) lead=10;
  else if (d[27:24]!=0) lead=9;
  else if (d[23:20]!=0) lead=8;
  else if (d[19:16]!=0) lead=6;
  else if (d[15:12]!=0) lead=5;
  else lead=4;                     // position of the "$"
  money_left=(i>lead)?" ":money_at(d,lead-i);
 end endfunction

 // Whole number, left-aligned: character i from the left
 function [7:0] count_left;
 input [19:0] d; input [5:0] i;
 reg [2:0] left;
 begin
  if      (d[19:16]!=0) left=4;
  else if (d[15:12]!=0) left=3;
  else if (d[11:8]!=0)  left=2;
  else if (d[7:4]!=0)   left=1;
  else left=0;
  count_left=(i>left)?" ":8'd48+d[4*(left-i)+:4];
 end endfunction

 // Whole number, right-aligned, no leading zeros. pos counts from the right.
 function [7:0] count_at;
 input [19:0] d; input [2:0] pos;
 reg [2:0] left;
 begin
  if      (d[19:16]!=0) left=4;
  else if (d[15:12]!=0) left=3;
  else if (d[11:8]!=0)  left=2;
  else if (d[7:4]!=0)   left=1;
  else left=0;
  count_at=(pos>left)?" ":8'd48+d[4*pos+:4];
 end endfunction
 function [7:0] digit;input [3:0] d;begin digit=8'd48+d;end endfunction
 function [7:0] small_money;
 input [39:0] b;input [3:0] k;input dollar;
 begin
  case(k)
   0:small_money=dollar?"$":digit(b[19:16]);
   1:small_money=dollar?digit(b[19:16]):digit(b[15:12]);
   2:small_money=dollar?digit(b[15:12]):digit(b[11:8]);
   3:small_money=dollar?digit(b[11:8]):".";
   4:small_money=dollar?".":digit(b[7:4]);
   5:small_money=dollar?digit(b[7:4]):digit(b[3:0]);
   6:small_money=dollar?digit(b[3:0]):" ";
   default:small_money=" ";
  endcase
 end endfunction
 function [7:0] txtch;
 input [8*24-1:0] txt; input [4:0] len; input [5:0] at;
 begin txtch=(at<len)?txt[8*(len-1-at)+:8]:" ";end
 endfunction

 // Digits above the two decimals (at least 1), for "+I.DD"
 function [4:0] int_len;
 input [31:0] b;
 begin
  if      (b[31:28]!=0) int_len=6;
  else if (b[27:24]!=0) int_len=5;
  else if (b[23:20]!=0) int_len=4;
  else if (b[19:16]!=0) int_len=3;
  else if (b[15:12]!=0) int_len=2;
  else int_len=1;
 end endfunction
 // "+I.DD" (or "-I.DD"): character pos from the right, " " past the sign
 function [7:0] signed_at;
 input [31:0] b; input neg; input [4:0] pos;
 reg [4:0] n;
 begin
  n=int_len(b);
  if(pos==0) signed_at=digit(b[3:0]);
  else if(pos==1) signed_at=digit(b[7:4]);
  else if(pos==2) signed_at=".";
  else if(pos<3+n) signed_at=digit(b[4*(pos-1)+:4]);
  else if(pos==3+n) signed_at=neg?"-":"+";
  else signed_at=" ";
 end endfunction
 // "+2.41 (+0.40%)": character pos from the right
 function [7:0] chg_at;
 input [31:0] db; input [31:0] pb; input neg; input [4:0] pos;
 reg [4:0] lp;
 begin
  lp=int_len(pb)+4;
  if(pos==0) chg_at=")";
  else if(pos==1) chg_at="%";
  else if(pos<2+lp) chg_at=signed_at(pb,neg,pos-2);
  else if(pos==2+lp) chg_at="(";
  else if(pos==3+lp) chg_at=" ";
  else chg_at=signed_at(db,neg,pos-4-lp);
 end endfunction

 // Text sprites. Each field is resolved from the pixel position.
 // Fonts: small 7x12, medium 11x19, large 15x27. ROM sprites have no CSS.
 reg text_area; reg [7:0] ch;
 reg [11:0] fg;
 reg [9:0] tx,ty;
 reg [4:0] nch;
 reg [4:0] cw,chh;
 reg [1:0] fsize;
 reg [8*24-1:0] str;
 reg [39:0] bcd;
 wire [19:0] row_shares = (y<365)?s0_d[19:0]:(y<395)?s1_d[19:0]:s2_d[19:0];
 wire row_fraction = (y<365)?fraction0:(y<395)?fraction1:fraction2;
 reg [2:0] kind;              // 0 string or price, 1 account money, 2 holdings row, 3 quantity,
                              // 4 index change "+0.40%", 5 selected change, 6 chart price label
 // Which index a "+0.40%" field shows (from x), its digits and their length
 wire [1:0] cidx=(x<150)?0:(x<364)?1:2;
 wire [31:0] pc_d={12'b0,(cidx==0)?p0_d:(cidx==1)?p1_d:p2_d};
 wire [4:0] pc_len=int_len(pc_d)+4;
 reg erase;                   // clear this field's box to ecol before drawing (hides the picture's text)
 reg [16:0] lab;              // one time label: {hh, mm, ss}
 reg [11:0] ecol;
 reg [5:0] indexchar;
 reg [9:0] offx,offy;
 integer control_idx;
 reg [9:0] sel_x,sel_y,sel_w,sel_h;
 always @(*) begin
  text_area=0;ch=" ";fg=WHITE;tx=0;ty=0;nch=0;cw=7;chh=12;fsize=0;str=0;
  bcd=d0;indexchar=0;offx=0;offy=0;kind=0;erase=0;ecol=BG;lab=0;
  // Data values and text. These exact locations mirror V11 HTML.
  if(x>=18 && x<168 && y>=29 && y<56) begin
   tx=18;ty=29;cw=15;chh=27;fsize=2;nch=8;
   str={digit(hh/10),digit(hh%10),":",digit(mm/10),digit(mm%10),":",digit(ss/10),digit(ss%10)};text_area=1;erase=1;
  end
  else if(x>=511 && x<630 && y>=16 && y<28) begin
   ty=16;text_area=1;erase=1;
   case(market_state)
    0:begin str="MARKET CLOSED";nch=13;fg=RED;end
    1:begin str="MARKET OPENS SOON";nch=17;fg=12'hfd5;end
    2:begin str="MARKET OPEN";nch=11;fg=GREEN;end
    default:begin str="MARKET CLOSING";nch=14;fg=12'hfd5;end
   endcase
   tx=10'd630-nch*7;
  end
  else if(x>=500 && x<630 && y>=37 && y<49) begin
   // "CLOSES IN 05:29:58" or "OPENS IN 18:00:00", right-aligned
   tx=504;ty=37;cw=7;chh=12;nch=18;fg=MUTED;text_area=1;erase=1;
   str={((market_state==2 || market_state==3)?"CLOSES IN ":"OPENS IN  "),
        digit(cd_hh/10),digit(cd_hh%10),":",digit(cd_mm/10),digit(cd_mm%10),":",digit(cd_ss/10),digit(cd_ss%10)};
  end
  else if(x>=18 && x<84 && y>=88 && y<107) begin tx=18;ty=88;cw=11;chh=19;fsize=1;nch=6;bcd=d0;text_area=1;erase=1;end
  else if(x>=231 && x<297 && y>=88 && y<107) begin tx=231;ty=88;cw=11;chh=19;fsize=1;nch=6;bcd=d1;text_area=1;erase=1;end
  else if(x>=433 && x<499 && y>=88 && y<107) begin tx=433;ty=88;cw=11;chh=19;fsize=1;nch=6;bcd=d2;text_area=1;erase=1;end
  // Change since the open next to each price: "+0.40%", or "--" before the open
  else if(y>=94 && y<106 && ((x>=86 && x<150) || (x>=299 && x<364) || (x>=502 && x<566))) begin
   ty=94;text_area=1;erase=1;
   tx=(cidx==0)?86:(cidx==1)?299:502;
   if(has_open[cidx]) begin kind=4;nch=9;fg=chg_down[cidx]?RED:GREEN;end
   else begin str="--";nch=2;fg=MUTED;end
  end
  else if(x>=18 && x<226 && y>=133 && y<152) begin
   tx=18;ty=133;cw=11;chh=19;fsize=1;
   case(selected) 0:str="SPY / S&P 500 ETF";1:str="QQQ / NASDAQ";default:str="DIA / DOW JONES";endcase
   nch=(selected==0)?17:(selected==1)?12:15;text_area=1;erase=1;
  end
  else if(x>=18 && x<180 && y>=154 && y<166) begin
   tx=18;ty=154;fg=MUTED;
   case(range_sel) 0:begin str="LAST 1 MINUTE";nch=13;end
    1:begin str="LAST 5 MINUTES";nch=14;end
    2:begin str="LAST 30 MINUTES";nch=15;end
    3:begin str="LAST 1 HOUR";nch=11;end
    4:begin str="LAST 5 HOURS";nch=12;end
    default:begin str="TODAY / 1 DAY";nch=13;end endcase text_area=1;erase=1;
  end
  else if(x>=348 && x<452 && y>=131 && y<150) begin tx=348;ty=131;cw=11;chh=19;fsize=1;nch=7;bcd=dsel;text_area=1;erase=1;end
  // Under the big price: "+2.41 (+0.40%)", right-aligned at x 453
  else if(x>=341 && x<453 && y>=153 && y<165) begin
   tx=341;ty=153;text_area=1;erase=1;
   if(has_open[selected]) begin kind=5;nch=16;fg=chg_down[selected]?RED:GREEN;end
   else begin tx=439;str="--";nch=2;fg=MUTED;end
  end
  // Price labels on the right of the chart, centered on the grid lines
  else if(axis_has && x>=411 && x<453 && ((y>=213 && y<225) || (y>=255 && y<267) ||
          (y>=297 && y<309) || (y>=339 && y<351) || (y>=381 && y<393))) begin
   tx=411;ty=(y<240)?213:(y<282)?255:(y<324)?297:(y<366)?339:381;
   kind=6;nch=6;fg=MUTED;text_area=1;erase=1;
  end
  // Chart's time axis
  // Toolbar: the six time-range tabs (the selected one is highlighted below)
  else if(y>=184 && y<196 && x>=18 && x<252) begin
   ty=184;fg=MUTED;text_area=1;erase=1;nch=2;
   if(x<60)       begin tx=24; str="1MIN"; nch=4;fg=(range_sel==0)?WHITE:MUTED;end
   else if(x<102) begin tx=66; str="5MIN"; nch=4;fg=(range_sel==1)?WHITE:MUTED;end
   else if(x<151) begin tx=108;str="30MIN";nch=5;fg=(range_sel==2)?WHITE:MUTED;end
   else if(x<179) begin tx=157;str="1H";   fg=(range_sel==3)?WHITE:MUTED;end
   else if(x<207) begin tx=185;str="5H";   fg=(range_sel==4)?WHITE:MUTED;end
   else           begin tx=213;str="1D";   fg=(range_sel==5)?WHITE:MUTED;end
  end
  // The five times under the chart (HH:MM, or HH:MM:SS for the second views).
  // First left-aligned, last right-aligned, the rest centered on their grid line.
  else if(y>=398 && y<410 && x>=18 && x<460) begin
   ty=398;fg=MUTED;nch=label_secs?8:5;text_area=1;erase=1;
   if(x<80)       begin lab=chart_labels[16:0];  tx=20;end
   else if(x<166) begin lab=chart_labels[33:17]; tx=label_secs?89:100;end
   else if(x<264) begin lab=chart_labels[50:34]; tx=label_secs?187:198;end
   else if(x<362) begin lab=chart_labels[67:51]; tx=label_secs?284:295;end
   else           begin lab=chart_labels[84:68]; tx=label_secs?396:417;end
   str=label_secs ? {digit(lab[16:12]/10),digit(lab[16:12]%10),":",digit(lab[11:6]/10),digit(lab[11:6]%10),":",
                     digit(lab[5:0]/10),digit(lab[5:0]%10)}
                  : {digit(lab[16:12]/10),digit(lab[16:12]%10),":",digit(lab[11:6]/10),digit(lab[11:6]%10)};
  end
  else if(x>=478 && x<620 && y>=170 && y<189) begin tx=478;ty=170;cw=11;chh=19;fsize=1;kind=1;bcd=total_d;nch=14;text_area=1;erase=1;ecol=12'h112;end
  else if(x>=478 && x<620 && y>=214 && y<233) begin tx=478;ty=214;cw=11;chh=19;fsize=1;kind=1;bcd=cash_d;nch=14;text_area=1;erase=1;ecol=12'h112;end
  else if(x>=478 && x<620 && y>=257 && y<276) begin tx=478;ty=257;cw=11;chh=19;fsize=1;kind=1;bcd=inv_d;nch=14;text_area=1;erase=1;ecol=12'h112;end
  else if(x>=478 && x<620 && ((y>=344 && y<356) || (y>=374 && y<386) || (y>=404 && y<416))) begin
   // "SPY  0.05    $300.00": ticker, shares (right-aligned), value (right-aligned).
   // Rows sit between the picture's divider lines at y 335, 365, and 395.
   tx=478;ty=(y<365)?344:(y<395)?374:404;kind=2;nch=20;text_area=1;erase=1;
   fg=(ty==344 && shares0!=0 || ty==374 && shares1!=0 ||
       ty==404 && shares2!=0) ? WHITE : MUTED;
  end
  // Order line next to the Buy / Sell buttons: dollar amount and the last result
  else if(x>=140 && x<196 && y>=427 && y<439) begin tx=140;ty=427;kind=3;nch=8;fg=MUTED;text_area=1;erase=1;end
  else if(x>=196 && x<370 && y>=427 && y<439) begin
   tx=196;ty=427;nch=24;text_area=1;erase=1;
   if(typing) begin
    str=typing_sell?"SELL: ENTER=OK  ESC=STOP":"BUY:  ENTER=OK  ESC=STOP";
    fg=typing_sell?RED:GREEN;
   end
   else case(order_status)
    0:begin str="READY                   ";fg=MUTED;end
    1:begin str="ORDER FILLED            ";fg=GREEN;end
    2:begin str="CLOSED / WAIT FOR QUOTE ";fg=RED;end
    3:begin str="INSUFFICIENT CASH       ";fg=RED;end
    4:begin str="INSUFFICIENT SHARES     ";fg=RED;end
    6:begin str="PROCESSING              ";fg=MUTED;end
    default:begin str="INVALID ORDER           ";fg=RED;end
   endcase
  end
  else if(x>=18 && x<200 && y>=460 && y<472) begin
   tx=18;ty=460;fg=MUTED;nch=22;text_area=1;      // 24 characters at most
   case(selected) 0:str="INDEX SPY  UART LIVE  ";1:str="INDEX QQQ  UART LIVE  ";
    default:str="INDEX DIA  UART LIVE  "; endcase
  end
  // Modal text
  if(modal && x>=194 && x<455 && y>=129 && y<355) begin
   text_area=0;ch=" ";fg=WHITE;fsize=0;cw=7;chh=12;str=0;nch=0;
   if(y>=149 && y<168) begin tx=205;ty=149;cw=11;chh=19;fsize=1;str=sell_mode?"Sell Order":"Buy Order";nch=sell_mode?10:9;text_area=1;end
   else if(y>=182 && y<194 && x>=207 && x<299) begin tx=207;ty=182;str="Shares";nch=6;text_area=1;end
   else if(y>=182 && y<194 && x>=318) begin tx=318;ty=182;str="Dollars";nch=7;text_area=1;end
   else if(y>=224 && y<243) begin tx=219;ty=224;cw=11;chh=19;fsize=1;
    str={digit(quantity/1000%10),digit(quantity/100%10),digit(quantity/10%10),digit(quantity%10)};nch=4;text_area=1;end
   else if(y>=296 && y<308) begin tx=253;ty=296;str="Confirm";nch=7;text_area=1;end
   else if(y>=333 && y<345) begin tx=230;ty=333;str="Demo only - no trade";nch=20;fg=MUTED;text_area=1;end
  end
  // Dynamic price digits override text when bcd assigned; if literal str is
  // zero this is the price field (other fields have a non-zero string).
  if(text_area) begin
   offx=x-tx;offy=y-ty;
   case(fsize)
    0:indexchar=offx/7;
    1:indexchar=offx/11;
    default:indexchar=offx/15;
   endcase
   if(x<tx || indexchar>=nch || offy>=chh) text_area=0;   // x<tx: left of the field
   else if(kind==1) ch=money_left(bcd,indexchar);
   else if(kind==2) begin
    if(indexchar<3) ch=(ty==344)?(indexchar==0?"S":indexchar==1?"P":"Y"):
                      (ty==374)?"Q":(indexchar==0?"D":indexchar==1?"I":"A");
    else if(indexchar>=4 && indexchar<9)
     case (indexchar)
      4: ch=row_fraction ? (row_shares[15:12]==0 ? " " : digit(row_shares[15:12])) : count_at(row_shares,4);
      5: ch=row_fraction ? digit(row_shares[11:8]) : count_at(row_shares,3);
      6: ch=row_fraction ? "." : count_at(row_shares,2);
      default: ch=digit(row_shares[4*(8-indexchar)+:4]);
     endcase
    else if(indexchar>=10)
     ch=money_at((ty==344)?v0_d:(ty==374)?v1_d:v2_d, 19-indexchar);
    else ch=" ";
   end
   else if(kind==3) ch=(indexchar==0)?"$":count_left(q_d,indexchar-1);
   else if(kind==4)    // "+0.40%" from the left
    ch=(indexchar<pc_len)?signed_at(pc_d,chg_down[cidx],pc_len-1-indexchar):(indexchar==pc_len)?"%":" ";
   else if(kind==5) ch=chg_at(cd_d,{12'b0,psel_d},chg_down[selected],15-indexchar);
   else if(kind==6) ch=(5-indexchar>=3+int_len({4'b0,ax_d}))?" ":signed_at({4'b0,ax_d},1'b0,5-indexchar);
   else if(str==0) ch=small_money(bcd,indexchar[3:0],(tx==348));
   else ch=txtch(str,nch,indexchar);
  end
 end

 reg [7:0] font_sm [0:4095];
 reg [15:0] font_md[0:8191],font_lg[0:8191];
 initial begin
  $readmemh("v11_font_sm.mem",font_sm);
  $readmemh("v11_font_md.mem",font_md);
  $readmemh("v11_font_lg.mem",font_lg);
 end
 reg [7:0] sm_q;
 reg [15:0] md_q,lg_q;
 wire [9:0] glyph_pos=x-tx;
 wire [4:0] gl_x=(fsize==0)?(glyph_pos%7):(fsize==1)?(glyph_pos%11):(glyph_pos%15);
 wire [4:0] gl_y=y-ty;
 always @(posedge clk) begin
  sm_q<=font_sm[{ch,gl_y[3:0]}];
  md_q<=font_md[{ch,gl_y}];
  lg_q<=font_lg[{ch,gl_y}];
 end
 wire glyph=(fsize==0)?sm_q[7-gl_x]:(fsize==1)?md_q[15-gl_x]:lg_q[15-gl_x];

 // Widget backgrounds and selection highlights.
 reg [11:0] px;
 reg border_active,fill_active;
 reg [9:0] fx,fy,fw,fh;
 always @(*) begin
  px=palette_rgb(fb_q);
  border_active=0;fill_active=0;fx=0;fy=0;fw=0;fh=0;
  // Selected toolbar tabs: backgrounds are reconstructed at run time.
  if(range_sel==0) begin fx=20;fy=180;fw=22;fh=21;end
  else if(range_sel==1) begin fx=44;fy=180;fw=31;fh=21;end
  else if(range_sel==2) begin fx=76;fy=180;fw=25;fh=21;end
  else if(range_sel==3) begin fx=103;fy=180;fw=25;fh=21;end
  else begin fx=128;fy=180;fw=18;fh=21;end
  if(x>=fx && x<fx+fw && y>=fy && y<fy+fh) fill_active=1;
  if((line_mode && x>=154 && x<190 && y>=180 && y<201) ||
     (!line_mode && x>=190 && x<233 && y>=180 && y<201)) fill_active=1;
  // Blank areas: the toolbar (it does nothing), the picture's "Closes in",
  // and the picture's footer. Then each live field clears its own box.
  if((x>=16 && x<252 && y>=176 && y<206) || (x>=495 && x<632 && y>=32 && y<54) ||
     (x>=16 && x<340 && y>=455 && y<478)) px=BG;
  if(erase) px=ecol;
  // The selected time-range tab gets a lighter box
  if(y>=181 && y<199 && ((range_sel==0 && x>=18 && x<58) || (range_sel==1 && x>=60 && x<100) ||
     (range_sel==2 && x>=102 && x<149) || (range_sel==3 && x>=151 && x<177) ||
     (range_sel==4 && x>=179 && x<205) || (range_sel==5 && x>=207 && x<233))) px=12'h343;
  // Underline follows the actively selected instrument (not fixed at SPY).
  if(y==60 && ((selected==0 && x>=18 && x<207) ||
               (selected==1 && x>=219 && x<408) ||
               (selected==2 && x>=421 && x<622))) px=WHITE;
  // The trading/chart controls are image-backed and gain a subtle focus outline.
  case(focus)
   0:begin fx=18;fy=61;fw=200;fh=58;end
   1:begin fx=218;fy=61;fw=202;fh=58;end
   2:begin fx=420;fy=61;fw=202;fh=58;end
   3:begin fx=20;fy=180;fw=22;fh=21;end
   4:begin fx=44;fy=180;fw=31;fh=21;end
   5:begin fx=76;fy=180;fw=25;fh=21;end
   6:begin fx=103;fy=180;fw=25;fh=21;end
   7:begin fx=128;fy=180;fw=18;fh=21;end
   8:begin fx=154;fy=180;fw=36;fh=21;end
   9:begin fx=190;fy=180;fw=43;fh=21;end
   10:begin fx=18;fy=423;fw=53;fh=21;end
   default:begin fx=79;fy=423;fw=53;fh=21;end
  endcase
  border_active=keyboard_enabled && !modal && (x>=fx && x<fx+fw && y>=fy && y<fy+fh)
               &&(x==fx || x==fx+fw-1 || y==fy || y==fy+fh-1);
  if(inside_chart)
   px=(grid && !erase)?(base?12'h445:12'h333):12'h111;   // the price line is added by chart_view
  if(text_area && glyph) px=fg;
  if(border_active) px=12'h9bc;
  // Modal: overlay content over a dimmed background. Physical controls are
  // visual only; Enter closes modal, it never executes a financial trade.
  if(modal) begin
   px={1'b0,px[11:9],1'b0,px[7:5],1'b0,px[3:1]};
   if(x>=188 && x<=457 && y>=127 && y<=354) begin
    px=12'h1b2;
    if(x==188 || x==457 || y==127 || y==354) px=12'h586;
    if(x>=201 && x<=446 && y>=175 && y<=207) px=12'h253;
    if(x>=204 && x<=319 && y>=175 && y<=207 && !dollars_mode) px=12'h455;
    if(x>=321 && x<=441 && y>=175 && y<=207 && dollars_mode) px=12'h455;
    if(x>=205 && x<=440 && y>=218 && y<=254) px=12'h111;
    if((x>=205 && x<=440) && (y==218 || y==254)) px=12'h586;
    if((x==205 || x==440) && y>=218 && y<=254) px=12'h586;
    if(x>=205 && x<=440 && y>=285 && y<=319) px=12'hdde;
    if(text_area && glyph) px=(y>=285 && y<=319)?12'h111:WHITE;
   end
  end
 end
 initial begin rgb=0;hs=1;vs=1;end
 always @(posedge clk) begin
  if(rst) begin rgb<=0;hs<=1;vs<=1;end
  else if(pixel_tick) begin
   rgb<=video_on?px:12'h000;
   hs<=hsync_in;vs<=vsync_in;
  end
 end
endmodule
