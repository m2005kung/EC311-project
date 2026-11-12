`timescale 1ns / 1ps

// Top level for the Wall Street Trading Clock and Market Dashboard
// on the Nexys A7-100T. It connects every module to the board pins
// (see constraints/nexys_a7.xdc).
// BTNL / BTNR pick the previous / next index (S&P 500, NASDAQ, Dow).
// BTNU buys and BTND sells the selected quantity of the selected index.
// BTNC is not used yet (free for a new feature).
// SW1-0 set the fast-buy quantity: 1, 5, 10, or 25 units.
// SW2 makes BTND sell all units of the selected index.
// SW3 shows the MA16 line, SW4 the Bollinger bands, SW5 candles on the chart.
// SW6 picks the strategy: 0 MA cross, 1 Bollinger.
// SW13 is demo mode (the clock runs 60 times faster).
// SW14 makes the 7-seg show the countdown, not the clock.
// SW15 turns on automatic trading (stretch goal, strategy module).
// LED0 is market open, LED2-1 show market_state, LED3 is a rejected trade,
// LED4 is a packet error, LED15 is automatic trading on.
// Prices and the time come in on uart_rx_in from host/ (Python).
// The VGA screen shows the dashboard and a chart of the selected index.
//
// Index numbers, used in every module: 0 = S&P 500, 1 = NASDAQ, 2 = Dow Jones.
// Flat buses, used in every module:
//   prices_flat   [32*i +: 32] = price of index i, in cents
//   holdings_flat [16*i +: 16] = units of index i that the user owns
module top #(
    parameter CLK_FREQ = 100_000_000,   // board clock in Hz, testbenches can make it smaller
    parameter BAUD     = 115_200
    )(
    input         clk_100mhz,
    input         cpu_rst_n,    // red CPU RESET button, active-low
    input         btn_c,
    input         btn_u,
    input         btn_d,
    input         btn_l,
    input         btn_r,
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
    input         uart_rx_in    // serial data from the host computer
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

    // Debounce the buttons
    wire [4:0] btn_raw = {btn_c, btn_u, btn_d, btn_l, btn_r};
    wire [4:0] btn_level;
    wire [4:0] btn_pulse;

    genvar b;
    generate
        for (b = 0; b < 5; b = b + 1) begin : g_debounce
            debounce #(.CLK_FREQ(CLK_FREQ)) u_debounce (
                .clk      (clk),
                .rst      (rst),
                .btn_in   (btn_raw[b]),
                .btn_level(btn_level[b]),
                .btn_pulse(btn_pulse[b])
            );
        end
    endgenerate

    wire btn_c_pulse = btn_pulse[4];
    wire btn_u_pulse = btn_pulse[3];
    wire btn_d_pulse = btn_pulse[2];
    wire btn_l_pulse = btn_pulse[1];
    wire btn_r_pulse = btn_pulse[0];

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

    price_store u_price_store (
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

    // Trading controls (the buttons, or the strategy in auto mode)
    wire        auto_mode = sw[15];
    wire [1:0]  sel_index;
    wire [15:0] qty;
    wire        sell_all;
    wire        buy_req;
    wire        sell_req;

    wire        auto_buy;
    wire        auto_sell;
    wire [1:0]  auto_last_action;

    ui_ctrl u_ui_ctrl (
        .clk        (clk),
        .rst        (rst),
        .btn_prev   (btn_l_pulse),
        .btn_next   (btn_r_pulse),
        .btn_buy    (btn_u_pulse),
        .btn_sell   (btn_d_pulse),
        .sw_qty     (sw[1:0]),
        .sw_sell_all(sw[2]),
        .auto_mode  (auto_mode),
        .auto_buy   (auto_buy),
        .auto_sell  (auto_sell),
        .sel_index  (sel_index),
        .qty        (qty),
        .sell_all   (sell_all),
        .buy_req    (buy_req),
        .sell_req   (sell_req)
    );

    // Stretch goal: the strategy watches the selected index only
    strategy u_strategy (
        .clk        (clk),
        .rst        (rst),
        .enable     (auto_mode & market_open),
        .watch_index(sel_index),
        .price_valid(price_update),
        .price_index(update_index),
        .prices_flat(prices_flat),
        .buy        (auto_buy),
        .sell       (auto_sell),
        .last_action(auto_last_action)
    );

    wire [31:0]               cash;
    wire [16*NUM_INDEXES-1:0] holdings_flat;
    wire                      trade_done;
    wire                      trade_rejected;

    portfolio u_portfolio (
        .clk           (clk),
        .rst           (rst),
        .buy           (buy_req),
        .sell          (sell_req),
        .sel_index     (sel_index),
        .qty           (qty),
        .sell_all      (sell_all),
        .market_open   (market_open),
        .prices_flat   (prices_flat),
        .cash          (cash),
        .holdings_flat (holdings_flat),
        .trade_done    (trade_done),
        .trade_rejected(trade_rejected)
    );

    wire [31:0] total_value;
    wire [31:0] pnl;           // signed
    wire [15:0] pnl_pct_bp;    // signed, hundredths of a percent

    portfolio_value u_portfolio_value (
        .cash         (cash),
        .holdings_flat(holdings_flat),
        .prices_flat  (prices_flat),
        .total_value  (total_value),
        .pnl          (pnl),
        .pnl_pct_bp   (pnl_pct_bp)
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

    // Chart switches, synced to the clock
    reg [3:0] chart_sw_s0 = 0, chart_sw_s1 = 0;
    always @(posedge clk) begin
        chart_sw_s0 <= sw[6:3];
        chart_sw_s1 <= chart_sw_s0;
    end
    wire ma_on      = chart_sw_s1[0];   // SW3
    wire bands_on   = chart_sw_s1[1];   // SW4
    wire candles_on = chart_sw_s1[2];   // SW5
    wire strat_sel  = chart_sw_s1[3];   // SW6

    // Price history and the chart of the selected index
    wire [10:0]  hist_addr;
    wire [128:0] hist_data;
    wire [8:0]   cdl_addr;
    wire [127:0] cdl_data;
    wire         meta_has;
    wire [8:0]   meta_first, meta_last;
    wire [31:0]  meta_min, meta_max;

    chart_history u_chart_hist (
        .clk         (clk),
        .rst         (rst),
        .price_update(price_update),
        .update_index(update_index),
        .prices_flat (prices_flat),
        .hh          (hh),
        .mm          (mm),
        .market_open (market_open),
        .rd_hist_addr(hist_addr),
        .rd_hist_data(hist_data),
        .rd_cdl_addr (cdl_addr),
        .rd_cdl_data (cdl_data),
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
        .ma_on     (ma_on),
        .bands_on  (bands_on),
        .candles_on(candles_on),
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
        .cdl_addr  (cdl_addr),
        .cdl_data  (cdl_data),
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
        .holdings_flat   (holdings_flat),
        .sel_index       (sel_index),
        .qty             (qty),
        .sell_all        (sell_all),
        .cash            (cash),
        .total_value     (total_value),
        .pnl             (pnl),
        .pnl_pct_bp      (pnl_pct_bp),
        .auto_mode       (auto_mode),
        .auto_last_action(auto_last_action),
        .strat_sel       (strat_sel),
        .ma_on           (ma_on),
        .bands_on        (bands_on),
        .candles_on      (candles_on),
        .axis_hi         (axis_hi),
        .axis_lo         (axis_lo),
        .char_code       (char_code),
        .char_color      (char_color)
    );

    wire [11:0] text_rgb;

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
        .hsync_out (vga_hs),
        .vsync_out (vga_vs),
        .rgb       (text_rgb)
    );

    // The chart is drawn on top of the text
    assign {vga_r, vga_g, vga_b} = chart_on ? chart_rgb : text_rgb;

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
    // led[3]     last trade was rejected (stays on until the next good trade)
    // led[4]     last packet had an error (stays on until the next good price)
    // led[15]    automatic trading on
    reg reject_led  = 1'b0;
    reg pkt_err_led = 1'b0;
    always @(posedge clk) begin
        if (rst) begin
            reject_led  <= 1'b0;
            pkt_err_led <= 1'b0;
        end
        else begin
            if (trade_rejected)
                reject_led <= 1'b1;
            else if (trade_done)
                reject_led <= 1'b0;

            if (pkt_error)
                pkt_err_led <= 1'b1;
            else if (pkt_price_valid)
                pkt_err_led <= 1'b0;
        end
    end

    assign led[0]     = market_open;
    assign led[2:1]   = market_state;
    assign led[3]     = reject_led;
    assign led[4]     = pkt_err_led;
    assign led[14:5]  = 10'b0;
    assign led[15]    = auto_mode;

endmodule
