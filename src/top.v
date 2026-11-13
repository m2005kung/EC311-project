`timescale 1ns / 1ps

// Top level for the Wall Street Trading Clock and Market Dashboard
// on the Nexys A7-100T. It connects every module to the board pins
// (see constraints/nexys_a7.xdc).
// SW1-0 pick the index on the chart: 0 SPY, 1 QQQ, 2 or 3 DIA.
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
    parameter BAUD     = 115_200
    )(
    input         clk_100mhz,
    input         cpu_rst_n,    // red CPU RESET button, active-low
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

    clock #(.RESET_HH(9), .RESET_MM(31), .RESET_SS(5), .RESET_WEEKDAY(3)) u_clock (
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
        .byte_valid   (rx_valid && !sw[15]),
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

    // SW1-0 pick the index on the chart, synced to the clock
    reg [1:0] sel_s0 = 0, sel_s1 = 0;
    always @(posedge clk) begin
        sel_s0 <= sw[1:0];
        sel_s1 <= sel_s0;
    end
    wire [1:0] sel_index = (sel_s1 == 2'd3) ? 2'd2 : sel_s1;

    // V11 appearance renderer. The original screen_layout/chart_view/vga_text
    // files remain in src/ for reference and their existing testbenches.
    // sw[15] enables keyboard navigation via the existing USB-UART port.
    // In that mode the UART packet parser is disabled to avoid corruption.
    wire [3:0] ui_focus;
    wire [1:0] ui_index;
    wire [2:0] ui_range;
    wire ui_line, ui_modal, ui_sell, ui_dollars;
    wire [15:0] ui_quantity;

    v11_keyboard u_v11_keyboard (
        .clk(clk), .rst(rst), .enable(sw[15]),
        .rx_byte(rx_byte), .rx_valid(rx_valid),
        .focus(ui_focus), .index_sel(ui_index),
        .range_sel(ui_range), .line_mode(ui_line),
        .modal(ui_modal), .sell_mode(ui_sell),
        .dollars_mode(ui_dollars), .quantity(ui_quantity)
    );

    reg [2:0] price_seen = 3'b000;
    always @(posedge clk) begin
        if (rst) price_seen <= 3'b000;
        else if (price_update && update_index < 3)
            price_seen[update_index] <= 1'b1;
    end

    wire [1:0] display_index = sw[15] ? ui_index : sel_index;
    v11_dashboard u_v11_dashboard (
        .clk(clk), .rst(rst), .pixel_tick(pixel_tick),
        .video_on(video_on), .x(px_x), .y(px_y),
        .hsync_in(hsync_raw), .vsync_in(vsync_raw),
        .hh(hh), .mm(mm), .ss(ss),
        .market_state(market_state),
        .cd_hh(cd_hh), .cd_mm(cd_mm), .cd_ss(cd_ss),
        .prices_flat(prices_flat), .price_seen(price_seen),
        .selected(display_index),
        .range_sel(sw[15] ? ui_range : 3'd4),
        .line_mode(sw[15] ? ui_line : sw[2]),
        .focus(ui_focus), .keyboard_enabled(sw[15]),
        .modal(sw[15] && ui_modal), .sell_mode(ui_sell),
        .dollars_mode(ui_dollars), .quantity(ui_quantity),
        .rgb({vga_r,vga_g,vga_b}), .hs(vga_hs), .vs(vga_vs)
    );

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
