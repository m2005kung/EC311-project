`timescale 1ns / 1ps

// Draws the price chart of the selected index on the VGA screen.
// One column per minute: 390 columns for 9:30 to 15:59. The chart scales
// itself to the day's low and high, with a little room above and below.
//
// It works in two parts:
//   1. Prep, while the screen is blank between frames (y 480-524): for
//      every column, read the history and work out the pixel rows of the
//      price, the MA16, the bands, and the candle. Save them in ytab.
//   2. Scan, while the screen is drawn: for each pixel, read ytab for
//      that column and check if the pixel row is on a line. No math here.
//
// chart_on is 1 when this pixel belongs to the chart; top then shows
// chart_rgb instead of the text. Both change on pixel_tick, in step with
// vga_text. axis_hi and axis_lo are the prices at the top and bottom of
// the chart, for the labels in screen_layout.
module chart_view #(
    parameter X0     = 80,     // left edge of the chart (pixels)
    parameter PLOT_W = 390,    // one column per minute
    parameter Y_TOP  = 200,    // top edge
    parameter Y_BOT  = 447     // bottom edge
    )(
    input              clk,
    input              rst,
    // What to show
    input      [1:0]   sel_index,
    input              ma_on,          // MA16 line
    input              bands_on,       // Bollinger bands
    input              candles_on,     // 5-minute candles instead of the line
    // From vga_sync
    input              pixel_tick,
    input      [9:0]   x,
    input      [9:0]   y,
    // From chart_history (for sel_index)
    input              meta_has,
    input      [8:0]   meta_first,
    input      [8:0]   meta_last,
    input      [31:0]  meta_min,
    input      [31:0]  meta_max,
    output reg [10:0]  hist_addr,      // {index, minute}
    input      [128:0] hist_data,      // {sma_valid, close, sma, up, dn}
    output reg [8:0]   cdl_addr,       // {index, candle}
    input      [127:0] cdl_data,       // {open, high, low, close}
    // To the screen
    output reg         chart_on,
    output reg [11:0]  chart_rgb,
    output reg [31:0]  axis_hi,        // cents at the top edge
    output reg [31:0]  axis_lo         // cents at the bottom edge
    );

    localparam PLOT_H    = Y_BOT - Y_TOP;   // 247
    localparam MIN_RANGE = 40;              // at least 40 cents tall

    localparam [11:0] WHITE   = 12'hFFF;
    localparam [11:0] GREEN   = 12'h0F0;
    localparam [11:0] RED     = 12'hF00;
    localparam [11:0] YELLOW  = 12'hFF0;
    localparam [11:0] MAGENTA = 12'hF0F;
    localparam [11:0] BORDER  = 12'h666;
    localparam [11:0] GRID    = 12'h333;

    // Pixel rows for each column, made during prep:
    //   [95] line valid  [94] MA valid  [93] candle valid  [92] candle up (green)
    //   then {low row, high row} spans: close, sma, up, dn, candle
    reg [95:0] ytab [0:511];
    reg [95:0] ytab_q = 0;

    initial begin
        chart_on  = 0;
        chart_rgb = 0;
        axis_hi   = 0;
        axis_lo   = 0;
        hist_addr = 0;
        cdl_addr  = 0;
    end

    // Part 1: prep, between frames

    // Span from row a to row b, smaller first: {low, high}
    function [17:0] span(input [8:0] a, input [8:0] b);
        span = (a < b) ? {a, b} : {b, a};
    endfunction

    // Divider for the scale: pixel rows per cent, times 65536
    reg         div_start = 0;
    wire [31:0] div_q;
    wire        div_done;
    reg  [31:0] div_den = 1;
    wire [31:0] div_num = PLOT_H << 16;
    udiv dv0(clk, rst, div_start, div_num, div_den, div_q, div_done);

    // States
    localparam P_IDLE  = 4'd0;
    localparam P_RANGE = 4'd1;
    localparam P_DIV   = 4'd2;
    localparam P_ADDR  = 4'd3;
    localparam P_WAIT  = 4'd4;
    localparam P_LOAD  = 4'd5;
    localparam P_C1    = 4'd6;
    localparam P_C2    = 4'd7;
    localparam P_C3    = 4'd8;
    localparam P_C4    = 4'd9;
    localparam P_WRITE = 4'd10;

    reg [3:0]  pstate = P_IDLE;
    reg        vblank_prev = 0;
    wire       vblank = (y >= 480);

    reg [1:0]  psel = 0;
    reg        has = 0;
    reg [8:0]  first = 0, last = 0;
    reg [6:0]  k_first = 0, k_last = 0;
    reg [31:0] dmin = 0, dmax = 0;
    reg [31:0] lo = 0, hi = 0, scale = 0;
    reg [8:0]  c = 0;                 // column (minute)
    reg [6:0]  k = 0;                 // candle
    reg [2:0]  off = 0;               // column inside the candle (0-4)
    reg        ma_bit = 0;

    // The 8 values of one column, and their pixel rows:
    //   0 close, 1 sma, 2 up, 3 dn, 4 open, 5 high, 6 low, 7 candle close
    reg [31:0] v    [0:7];
    reg        over [0:7];
    reg        under[0:7];
    reg [31:0] d    [0:7];
    reg [55:0] prod1[0:7];
    reg [55:0] prod [0:7];
    reg [8:0]  yv   [0:7];

    // The last column's rows, to join the lines
    reg        prev_line = 0, prev_ma = 0;
    reg [8:0]  prev_close = 0, prev_sma = 0, prev_up = 0, prev_dn = 0;

    // Range with padding, worked out from the latched day low and high
    wire [31:0] real_rng = dmax - dmin;
    wire [31:0] rng      = (real_rng < MIN_RANGE) ? MIN_RANGE : real_rng;
    wire [31:0] pad      = rng >> 3;
    wire [31:0] half     = (rng - real_rng) >> 1;
    wire [31:0] below    = pad + half;

    // This column's flags
    wire line_ok = has && (c >= first) && (c <= last);
    wire ma_ok   = line_ok && ma_bit;
    wire cdl_ok  = has && (k >= k_first) && (k <= k_last) && (off != 0) && (off != 4);

    // First and last candle numbers (minute * 205 / 1024 = minute / 5)
    wire [16:0] fx205 = meta_first * 8'd205;
    wire [16:0] lx205 = meta_last * 8'd205;

    integer j;
    initial begin
        for (j = 0; j < 8; j = j + 1) begin
            v[j] = 0; over[j] = 0; under[j] = 0; d[j] = 0; prod1[j] = 0; prod[j] = 0; yv[j] = 0;
        end
    end

    always @(posedge clk) begin
        div_start   <= 0;
        vblank_prev <= vblank;

        if (rst)
            pstate <= P_IDLE;
        else case (pstate)
            P_IDLE: begin
                if (vblank && !vblank_prev) begin   // a frame just ended
                    psel    <= sel_index;
                    has     <= meta_has;
                    first   <= meta_first;
                    last    <= meta_last;
                    k_first <= fx205[16:10];
                    k_last  <= lx205[16:10];
                    dmin    <= meta_has ? meta_min : 32'd0;
                    dmax    <= meta_has ? meta_max : 32'd0;
                    pstate  <= P_RANGE;
                end
            end

            P_RANGE: begin
                lo        <= (dmin > below) ? dmin - below : 32'd0;
                hi        <= ((dmin > below) ? dmin - below : 32'd0) + rng + {pad, 1'b0};
                div_den   <= rng + {pad, 1'b0};
                div_start <= 1;
                pstate    <= P_DIV;
            end

            P_DIV: begin
                if (div_done) begin
                    scale     <= div_q;
                    axis_hi   <= hi;
                    axis_lo   <= lo;
                    c         <= 0;
                    k         <= 0;
                    off       <= 0;
                    prev_line <= 0;
                    prev_ma   <= 0;
                    pstate    <= P_ADDR;
                end
            end

            P_ADDR: begin
                hist_addr <= {psel, c};
                cdl_addr  <= {psel, k};
                pstate    <= P_WAIT;
            end

            P_WAIT: pstate <= P_LOAD;               // memories answer next clock

            P_LOAD: begin
                ma_bit <= hist_data[128];
                v[0] <= hist_data[127:96];
                v[1] <= hist_data[95:64];
                v[2] <= hist_data[63:32];
                v[3] <= hist_data[31:0];
                v[4] <= cdl_data[127:96];
                v[5] <= cdl_data[95:64];
                v[6] <= cdl_data[63:32];
                v[7] <= cdl_data[31:0];
                pstate <= P_C1;
            end

            // Price to pixel row: row = Y_BOT - (v - lo) * scale / 65536,
            // pinned to the top or bottom edge if v is outside the chart
            P_C1: begin
                for (j = 0; j < 8; j = j + 1) begin
                    over[j]  <= (v[j] >= hi);
                    under[j] <= (v[j] <= lo);
                    d[j]     <= v[j] - lo;
                end
                pstate <= P_C2;
            end

            P_C2: begin
                for (j = 0; j < 8; j = j + 1)
                    prod1[j] <= d[j] * scale[23:0];
                pstate <= P_C3;
            end

            P_C3: begin
                for (j = 0; j < 8; j = j + 1)
                    prod[j] <= prod1[j];
                pstate <= P_C4;
            end

            P_C4: begin
                for (j = 0; j < 8; j = j + 1)
                    yv[j] <= over[j]  ? Y_TOP :
                             under[j] ? Y_BOT : Y_BOT - prod[j][24:16];
                pstate <= P_WRITE;
            end

            P_WRITE: begin
                ytab[c] <= {line_ok, ma_ok, cdl_ok, (v[7] >= v[4]),
                            prev_line ? span(yv[0], prev_close) : {yv[0], yv[0]},
                            prev_ma   ? span(yv[1], prev_sma)   : {yv[1], yv[1]},
                            prev_ma   ? span(yv[2], prev_up)    : {yv[2], yv[2]},
                            prev_ma   ? span(yv[3], prev_dn)    : {yv[3], yv[3]},
                            (off == 2) ? span(yv[5], yv[6]) : span(yv[4], yv[7]),
                            2'b00};
                prev_line  <= line_ok;
                prev_ma    <= ma_ok;
                prev_close <= yv[0];
                prev_sma   <= yv[1];
                prev_up    <= yv[2];
                prev_dn    <= yv[3];

                if (c == PLOT_W - 1)
                    pstate <= P_IDLE;
                else begin
                    c <= c + 1;
                    if (off == 4) begin
                        off <= 0;
                        k   <= k + 1;
                    end
                    else
                        off <= off + 1;
                    pstate <= P_ADDR;
                end
            end

            default: pstate <= P_IDLE;
        endcase
    end

    // Part 2: scan, while the screen is drawn

    // Read this column's rows (x is steady for 4 clocks, like the font ROM)
    wire [9:0] col = x - X0;
    always @(posedge clk)
        ytab_q <= ytab[col[8:0]];

    wire       line_v  = ytab_q[95];
    wire       ma_v    = ytab_q[94];
    wire       cdl_v   = ytab_q[93];
    wire       cdl_up  = ytab_q[92];

    // Is this pixel row inside the span {low row, high row}?
    function in_span(input [9:0] row, input [17:0] s);
        in_span = (row >= s[17:9]) && (row <= s[8:0]);
    endfunction

    wire in_plot = (x >= X0) && (x < X0 + PLOT_W) && (y >= Y_TOP) && (y <= Y_BOT);
    wire on_edge = (x == X0) || (x == X0 + PLOT_W - 1) || (y == Y_TOP) || (y == Y_BOT);
    wire [9:0] dy = y - Y_TOP;
    wire on_hgrid = ((dy == 62) || (dy == 124) || (dy == 185)) && (x[2] == 0);
    wire on_vgrid = ((col == 60) || (col == 120) || (col == 180) || (col == 240) ||
                     (col == 300) || (col == 360)) && (y[2] == 0);

    wire hit_line  = !candles_on && line_v && in_span(y, ytab_q[91:74]);
    wire hit_cdl   =  candles_on && cdl_v  && in_span(y, ytab_q[19:2]);
    wire hit_sma   = ma_on    && ma_v && in_span(y, ytab_q[73:56]);
    wire hit_bands = bands_on && ma_v && (in_span(y, ytab_q[55:38]) || in_span(y, ytab_q[37:20]));

    // Pick the color, price on top, then MA, bands, and the grid
    always @(posedge clk) begin
        if (rst) begin
            chart_on  <= 0;
            chart_rgb <= 0;
        end
        else if (pixel_tick) begin
            chart_on <= in_plot && (hit_line || hit_cdl || hit_sma || hit_bands ||
                                    on_edge || on_hgrid || on_vgrid);
            if (hit_line)
                chart_rgb <= WHITE;
            else if (hit_cdl)
                chart_rgb <= cdl_up ? GREEN : RED;
            else if (hit_sma)
                chart_rgb <= YELLOW;
            else if (hit_bands)
                chart_rgb <= MAGENTA;
            else if (on_edge)
                chart_rgb <= BORDER;
            else
                chart_rgb <= GRID;
        end
    end

endmodule
