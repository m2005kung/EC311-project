`timescale 1ns / 1ps

// Top level for the Wall Street Trading Clock and Market Dashboard
// on the Nexys A7-100T. It connects every module to the board pins
// (see constraints/nexys_a7.xdc).
// Keys 1 / 2 / 3 on a USB keyboard (USB HOST port) pick the index on the
// chart: SPY / QQQ / DIA. SW1-0 also pick it (0 SPY, 1 QQQ, 2 or 3 DIA);
// whichever changed last wins. Trading uses the same index.
// Paper trading (Dylan): SW11-2 set the quantity (value + 1), raising SW15
// buys and raising SW12 sells. The account starts with $10,000.00.
// BTNC switches the VGA between our screen (live chart and account) and
// Rad's V11 screen (live prices and clock; its chart is demo data).
// SW13 is demo mode (the clock runs 60 times faster).
// SW14 makes the 7-seg show the countdown, not the clock.
// LED0 is market open, LED2-1 show market_state, LED4 is a packet error.
// Prices and the time come in on uart_rx_in from host/ (Python).
// The VGA screen shows the clock, the prices, and a chart of one index.
//
// Index numbers, used in every module: 0 = S&P 500 (SPY), 1 = NASDAQ (QQQ),
// 2 = Dow Jones (DIA). prices_flat [32*i +: 32] = price of index i, in cents.
module top #(
    parameter CLK_FREQ = 100_000_000,   // board clock in Hz, testbenches can make it smaller
    parameter BAUD     = 115_200,
    parameter [63:0] INITIAL_CASH_CENTS = 64'd1000000   // $10,000.00 to start
    )(
    input         clk_100mhz,
    input         cpu_rst_n,    // red CPU RESET button, active-low
    input         btn_c,        // center button: switch between the two screens
    input  [15:0] sw,
    output [15:0] led,
    output [6:0]  seg,          // segments a-g, active-low
    output        dp,           // decimal point, active-low
    output [7:0]  an,           // digit enables, active-low
    output [3:0]  vga_r,
    output [3:0]  vga_g,
    output [3:0]  vga_b,
    output        vga_hs,
    output        vga_vs,
    input         uart_rx_in,   // serial data from the host computer
    input         ps2_clk,      // USB keyboard clock, from the USB HOST port
    input         ps2_data      // USB keyboard data
    );

    localparam NUM_INDEXES = 3;
    localparam FAST_FACTOR = 60;   // demo mode speed-up of the clock

    wire clk = clk_100mhz;

    // Sync the active-low reset button to an active-high reset
    // Starts at 11, so the design also resets itself once after programming
    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk)
        rst_sync <= {rst_sync[0], ~cpu_rst_n};
    wire rst = rst_sync[1];

    // Time base and New York clock
    wire tick_1hz;
    wire tick_fast;

    // Time sync from the host (packet_parser, below)
    wire       time_valid;
    wire [4:0] time_hh;
    wire [5:0] time_mm;
    wire [5:0] time_ss;
    wire [2:0] time_weekday;

    // A time sync from the host restarts the tick counters, so the next
    // tick comes one full second after the sync (no drift between the two).
    tick_gen #(.CLK_FREQ(CLK_FREQ), .TICK_FREQ(1)) u_tick_1hz (
        .clk (clk),
        .rst (rst | time_valid),
        .tick(tick_1hz)
    );

    tick_gen #(.CLK_FREQ(CLK_FREQ), .TICK_FREQ(FAST_FACTOR)) u_tick_fast (
        .clk (clk),
        .rst (rst | time_valid),
        .tick(tick_fast)
    );

    wire sec_tick = sw[13] ? tick_fast : tick_1hz;

    wire [4:0] hh;
    wire [5:0] mm;
    wire [5:0] ss;
    wire [2:0] weekday;

    clock u_clock (
        .clk        (clk),
        .rst        (rst),
        .sec_tick   (sec_tick),
        .set_valid  (time_valid),
        .set_hh     (time_hh),
        .set_mm     (time_mm),
        .set_ss     (time_ss),
        .set_weekday(time_weekday),
        .hh         (hh),
        .mm         (mm),
        .ss         (ss),
        .weekday    (weekday)
    );

    wire [1:0] market_state;
    wire       market_open;
    wire [6:0] cd_hh;
    wire [5:0] cd_mm;
    wire [5:0] cd_ss;

    market_status u_market_status (
        .hh          (hh),
        .mm          (mm),
        .ss          (ss),
        .weekday     (weekday),
        .market_state(market_state),
        .market_open (market_open),
        .cd_hh       (cd_hh),
        .cd_mm       (cd_mm),
        .cd_ss       (cd_ss)
    );

    // UART price feed
    wire [7:0] rx_byte;
    wire       rx_valid;

    uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD(BAUD)) u_uart_rx (
        .clk  (clk),
        .rst  (rst),
        .rx   (uart_rx_in),
        .data (rx_byte),
        .valid(rx_valid)
    );

    wire        pkt_price_valid;
    wire [1:0]  pkt_price_index;
    wire [31:0] pkt_price_cents;
    wire        pkt_error;

    packet_parser u_packet_parser (
        .clk          (clk),
        .rst          (rst),
        .byte_in      (rx_byte),
        .byte_valid   (rx_valid),
        .price_valid  (pkt_price_valid),
        .price_index  (pkt_price_index),
        .price_cents  (pkt_price_cents),
        .time_valid   (time_valid),
        .time_hh      (time_hh),
        .time_mm      (time_mm),
        .time_ss      (time_ss),
        .time_weekday (time_weekday),
        .packet_error (pkt_error)
    );

    wire [32*NUM_INDEXES-1:0] prices_flat;
    wire                      price_update;
    wire [1:0]                update_index;

    // Starting prices before data arrives: the June 12, 2025 open (Rad)
    price_store #(.RESET_PRICE_0(32'd60006), .RESET_PRICE_1(32'd53090), .RESET_PRICE_2(32'd42818)) u_price_store (
        .clk         (clk),
        .rst         (rst),
        .freeze      (~market_open),
        .price_valid (pkt_price_valid),
        .price_index (pkt_price_index),
        .price_cents (pkt_price_cents),
        .prices_flat (prices_flat),
        .price_update(price_update),
        .update_index(update_index)
    );

    // VGA output
    wire       pixel_tick;
    wire       video_on;
    wire       hsync_raw;
    wire       vsync_raw;
    wire [9:0] px_x;
    wire [9:0] px_y;

    vga_sync u_vga_sync (
        .clk       (clk),
        .rst       (rst),
        .pixel_tick(pixel_tick),
        .video_on  (video_on),
        .hsync     (hsync_raw),
        .vsync     (vsync_raw),
        .x         (px_x),
        .y         (px_y)
    );

    // Trading switches (Dylan): debounced. SW1-0 pick the stock, SW11-2 the
    // quantity (value + 1), raising SW15 buys and raising SW12 sells.
    wire        buy, sell;
    wire [1:0]  sw_sel;                  // SW1-0: 0 SPY, 1 QQQ, 2 or 3 DIA
    wire [10:0] trade_quantity;

    trade_controls #(.STABLE_CYCLES((CLK_FREQ < 50) ? 1 : CLK_FREQ / 50))
        u_trade_controls (
        .clk(clk), .rst(rst), .sw(sw), .buy(buy), .sell(sell),
        .stock(sw_sel), .quantity(trade_quantity)
    );

    // Pick the index for the chart and for trading: keys 1 / 2 / 3, or SW1-0.
    // Whichever changed last wins, so the switches still work without a keyboard.
    wire [1:0] kb_sel;
    keyboard #(CLK_FREQ) u_keyboard(clk, rst, ps2_clk, ps2_data, kb_sel);

    reg [1:0] sel_index = 0, kb_prev = 0, sw_prev = 0;
    always @(posedge clk) begin
        kb_prev <= kb_sel;
        sw_prev <= sw_sel;
        if (rst)
            sel_index <= sw_sel;
        else if (kb_sel != kb_prev)
            sel_index <= kb_sel;
        else if (sw_sel != sw_prev)
            sel_index <= sw_sel;
    end

    // A stock can be traded once a nonzero price came in while the market was open
    reg [2:0] quote_valid = 0;
    always @(posedge clk) begin
        if (rst)
            quote_valid <= 0;
        else if (market_open && pkt_price_valid && pkt_price_index < 3)
            quote_valid[pkt_price_index] <= (pkt_price_cents != 0);
    end

    // Paper trading account (Dylan): trades the index on the chart
    wire [63:0] cash_cents;
    wire [95:0] holdings_flat;
    wire [65:0] total_cents;
    wire [2:0]  trade_status;

    portfolio #(.INITIAL_CASH_CENTS(INITIAL_CASH_CENTS)) u_portfolio (
        .clk(clk), .rst(rst), .market_open(market_open),
        .buy(buy), .sell(sell), .stock(sel_index), .quantity(trade_quantity),
        .prices_flat(prices_flat), .quote_valid(quote_valid),
        .cash_cents(cash_cents), .holdings_flat(holdings_flat),
        .total_cents(total_cents), .status(trade_status)
    );

    // Price history and the chart of the selected index
    wire [10:0] hist_addr;
    wire [31:0] hist_data;
    wire        meta_has;
    wire [8:0]  meta_first, meta_last;
    wire [31:0] meta_min, meta_max;

    chart_history u_chart_hist (
        .clk         (clk),
        .rst         (rst),
        .price_update(price_update),
        .update_index(update_index),
        .prices_flat (prices_flat),
        .hh          (hh),
        .mm          (mm),
        .market_open (market_open),
        .rd_addr     (hist_addr),
        .rd_data     (hist_data),
        .meta_index  (sel_index),
        .meta_has    (meta_has),
        .meta_first  (meta_first),
        .meta_last   (meta_last),
        .meta_min    (meta_min),
        .meta_max    (meta_max)
    );

    wire        chart_on;
    wire [11:0] chart_rgb;
    wire [31:0] axis_hi, axis_lo;

    chart_view u_chart_view (
        .clk       (clk),
        .rst       (rst),
        .sel_index (sel_index),
        .pixel_tick(pixel_tick),
        .x         (px_x),
        .y         (px_y),
        .meta_has  (meta_has),
        .meta_first(meta_first),
        .meta_last (meta_last),
        .meta_min  (meta_min),
        .meta_max  (meta_max),
        .hist_addr (hist_addr),
        .hist_data (hist_data),
        .chart_on  (chart_on),
        .chart_rgb (chart_rgb),
        .axis_hi   (axis_hi),
        .axis_lo   (axis_lo)
    );

    wire [6:0]  char_col;
    wire [4:0]  char_row;
    wire [7:0]  char_code;
    wire [11:0] char_color;

    screen_layout u_screen_layout (
        .char_col        (char_col),
        .char_row        (char_row),
        .hh              (hh),
        .mm              (mm),
        .ss              (ss),
        .weekday         (weekday),
        .market_state    (market_state),
        .cd_hh           (cd_hh),
        .cd_mm           (cd_mm),
        .cd_ss           (cd_ss),
        .prices_flat     (prices_flat),
        .sel_index       (sel_index),
        .axis_hi         (axis_hi),
        .axis_lo         (axis_lo),
        .cash_cents      (cash_cents),
        .total_cents     (total_cents),
        .holdings_flat   (holdings_flat),
        .trade_quantity  (trade_quantity),
        .trade_status    (trade_status),
        .char_code       (char_code),
        .char_color      (char_color)
    );

    wire [11:0] text_rgb;
    wire        text_hs, text_vs;

    vga_text u_vga_text (
        .clk       (clk),
        .rst       (rst),
        .pixel_tick(pixel_tick),
        .video_on  (video_on),
        .hsync_in  (hsync_raw),
        .vsync_in  (vsync_raw),
        .x         (px_x),
        .y         (px_y),
        .char_col  (char_col),
        .char_row  (char_row),
        .char_code (char_code),
        .char_color(char_color),
        .hsync_out (text_hs),
        .vsync_out (text_vs),
        .rgb       (text_rgb)
    );

    // The chart is drawn on top of the text
    wire [11:0] main_rgb = chart_on ? chart_rgb : text_rgb;

    // Rad's V11 screen: the same live clock, prices, and selected index.
    // Its chart and account cards are still demo data, and its toolbar,
    // focus outline, and trade pop-up are not used (no terminal keyboard).
    reg [2:0] price_seen = 3'b000;      // a price has come in for each index
    always @(posedge clk) begin
        if (rst)
            price_seen <= 3'b000;
        else if (price_update && update_index < 3)
            price_seen[update_index] <= 1'b1;
    end

    wire [11:0] v11_rgb;
    wire        v11_hs, v11_vs;

    v11_dashboard u_v11_dashboard (
        .clk(clk), .rst(rst), .pixel_tick(pixel_tick),
        .video_on(video_on), .x(px_x), .y(px_y),
        .hsync_in(hsync_raw), .vsync_in(vsync_raw),
        .hh(hh), .mm(mm), .ss(ss),
        .market_state(market_state),
        .cd_hh(cd_hh), .cd_mm(cd_mm), .cd_ss(cd_ss),
        .prices_flat(prices_flat), .price_seen(price_seen),
        .selected(sel_index),
        .range_sel(3'd4),               // 1 day
        .line_mode(1'b1),               // line chart
        .focus(4'd0), .keyboard_enabled(1'b0),
        .modal(1'b0), .sell_mode(1'b0),
        .dollars_mode(1'b0), .quantity(16'd0),
        .rgb(v11_rgb), .hs(v11_hs), .vs(v11_vs)
    );

    // BTNC switches between the two screens. Two flip-flops sync the button,
    // then it has to stay the same for 20 ms before a press counts.
    localparam BTN_STABLE = (CLK_FREQ < 50) ? 1 : CLK_FREQ / 50;
    reg [1:0]  btn_sync = 0;
    reg        btn_level = 0;
    reg [31:0] btn_count = 0;
    reg        show_v11 = 0;            // 0 = our screen, 1 = Rad's V11
    always @(posedge clk) begin
        btn_sync <= {btn_sync[0], btn_c};
        if (rst) begin
            btn_level <= 0;
            btn_count <= 0;
            show_v11  <= 0;
        end
        else if (btn_sync[1] == btn_level)
            btn_count <= 0;
        else if (btn_count == BTN_STABLE - 1) begin
            btn_count <= 0;
            btn_level <= btn_sync[1];
            if (btn_sync[1])            // pressed (not released)
                show_v11 <= !show_v11;
        end
        else
            btn_count <= btn_count + 1;
    end

    assign {vga_r, vga_g, vga_b} = show_v11 ? v11_rgb : main_rgb;
    assign vga_hs = show_v11 ? v11_hs : text_hs;
    assign vga_vs = show_v11 ? v11_vs : text_vs;

    // 7-seg display: HH.MM.SS (clock), or the countdown when sw[14] is on
    wire [6:0] show_h = sw[14] ? cd_hh : {2'b00, hh};
    wire [5:0] show_m = sw[14] ? cd_mm : mm;
    wire [5:0] show_s = sw[14] ? cd_ss : ss;

    wire [7:0] bcd_h;
    wire [7:0] bcd_m;
    wire [7:0] bcd_s;

    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) u_bcd_h (.bin(show_h),         .bcd(bcd_h));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) u_bcd_m (.bin({1'b0, show_m}), .bcd(bcd_m));
    bin_to_bcd #(.BIN_W(7), .DIGITS(2)) u_bcd_s (.bin({1'b0, show_s}), .bcd(bcd_s));

    seven_seg #(.CLK_FREQ(CLK_FREQ)) u_seven_seg (
        .clk       (clk),
        .rst       (rst),
        .digits    ({8'h00, bcd_h, bcd_m, bcd_s}),
        .dp_mask   (8'b0001_0100),   // dots after HH and MM
        .blank_mask(8'b1100_0000),   // left two digits off
        .seg       (seg),
        .dp        (dp),
        .an        (an)
    );

    // LEDs
    // led[0]     market open
    // led[2:1]   market_state
    // led[4]     last packet had an error (stays on until the next good price)
    reg pkt_err_led = 1'b0;
    always @(posedge clk) begin
        if (rst)
            pkt_err_led <= 1'b0;
        else if (pkt_error)
            pkt_err_led <= 1'b1;
        else if (pkt_price_valid)
            pkt_err_led <= 1'b0;
    end

    assign led[0]     = market_open;
    assign led[2:1]   = market_state;
    assign led[3]     = 1'b0;
    assign led[4]     = pkt_err_led;
    assign led[15:5]  = 11'b0;

endmodule
