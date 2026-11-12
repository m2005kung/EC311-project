`timescale 1ns / 1ps
// top: top-level module for the Wall Street Trading Clock and Market Dashboard.
// Connects every submodule to the board pins (Nexys A7-100T, see
// constraints/nexys_a7.xdc).
//
// Board controls:
//   btn_l / btn_r   select the previous / next index (S&P 500, NASDAQ, Dow)
//   btn_u           buy the selected quantity of the selected index
//   btn_d           sell the selected quantity of the selected index
//   btn_c           not used yet (free for a new feature)
//   sw[1:0]         fast-buy quantity preset: 1, 5, 10, or 25 units
//   sw[2]           sell all units of the selected index on btn_d
//   sw[13]          demo mode: the clock runs 60 times faster
//   sw[14]          7-segment display shows the countdown, not the clock
//   sw[15]          automatic trading (stretch goal: strategy module)
//
// Outputs: VGA screen, 7-segment display, LEDs (see "LEDs" below).
// Input:   uart_rx_in carries price and time packets from host/ (Python).
//
// Index numbering, used in every module:
//   0 = S&P 500, 1 = NASDAQ, 2 = Dow Jones
// Flattened buses, used in every module:
//   prices_flat   [32*i +: 32]  price of index i, in cents
//   holdings_flat [16*i +: 16]  units of index i that the user owns

module top #(
    parameter CLK_FREQ = 100_000_000,  // board clock in Hz; testbenches can make it smaller
    parameter BAUD     = 115_200
) (
    input  wire        clk_100mhz,
    input  wire        cpu_rst_n,      // red CPU RESET button, active low
    input  wire        btn_c,
    input  wire        btn_u,
    input  wire        btn_d,
    input  wire        btn_l,
    input  wire        btn_r,
    input  wire [15:0] sw,
    output wire [15:0] led,
    output wire [6:0]  seg,            // segments a-g, active low
    output wire        dp,             // decimal point, active low
    output wire [7:0]  an,             // digit enables, active low
    output wire [3:0]  vga_r,
    output wire [3:0]  vga_g,
    output wire [3:0]  vga_b,
    output wire        vga_hs,
    output wire        vga_vs,
    input  wire        uart_rx_in      // serial data from the host computer
);

    localparam NUM_INDEXES = 3;
    localparam FAST_FACTOR = 60;       // demo mode speed-up of the clock

    wire clk = clk_100mhz;

    // ------------------------------------------------------------------
    // Reset: synchronize the active-low button to an active-high reset
    // ------------------------------------------------------------------
    // Starts at 11, so the design also resets itself once after programming
    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk) rst_sync <= {rst_sync[0], ~cpu_rst_n};
    wire rst = rst_sync[1];

    // ------------------------------------------------------------------
    // Buttons
    // ------------------------------------------------------------------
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

    // ------------------------------------------------------------------
    // Time base and New York clock
    // ------------------------------------------------------------------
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

    // ------------------------------------------------------------------
    // UART price feed
    // ------------------------------------------------------------------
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

    // ------------------------------------------------------------------
    // Trading controls (manual buttons, or the strategy in auto mode)
    // ------------------------------------------------------------------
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

    // ------------------------------------------------------------------
    // VGA output
    // ------------------------------------------------------------------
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
        .char_code       (char_code),
        .char_color      (char_color)
    );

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
        .rgb       ({vga_r, vga_g, vga_b})
    );

    // ------------------------------------------------------------------
    // 7-segment display: HH.MM.SS (clock), or the countdown when sw[14] is on
    // ------------------------------------------------------------------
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

    // ------------------------------------------------------------------
    // LEDs
    // ------------------------------------------------------------------
    // led[0]     market open
    // led[2:1]   market_state
    // led[3]     last trade was rejected (stays on until the next good trade)
    // led[4]     last packet had an error (stays on until the next good price)
    // led[15]    automatic trading on
    reg reject_led;
    reg pkt_err_led;
    always @(posedge clk) begin
        if (rst) begin
            reject_led  <= 1'b0;
            pkt_err_led <= 1'b0;
        end else begin
            if (trade_rejected)       reject_led  <= 1'b1;
            else if (trade_done)      reject_led  <= 1'b0;
            if (pkt_error)            pkt_err_led <= 1'b1;
            else if (pkt_price_valid) pkt_err_led <= 1'b0;
        end
    end

    assign led[0]     = market_open;
    assign led[2:1]   = market_state;
    assign led[3]     = reject_led;
    assign led[4]     = pkt_err_led;
    assign led[14:5]  = 10'b0;
    assign led[15]    = auto_mode;

endmodule
