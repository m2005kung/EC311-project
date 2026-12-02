`timescale 1ns / 1ps

// Draws the price line of the selected index, for one of six time ranges:
//
//   range  view                      data
//   0      last 1 minute  (60 s)     seconds
//   1      last 5 minutes (300 s)    seconds
//   2      last 30 minutes (1800 s)  seconds
//   3      last 1 hour  (60 min)     minutes
//   4      last 5 hours (300 min)    minutes
//   5      the whole day, 9:30-16:00 minutes
//
// The chart is PLOT_W columns wide. Each column shows the data at its time;
// the "last" views end at the newest data, 1D starts at 9:30. The chart
// scales itself to the low and high of what is in the window.
//
// It works in two parts:
//   1. Prep, while the screen is blank between frames (y 480-524): go
//      through the columns twice. Pass 1 finds the window's low and high.
//      Pass 2 works out each column's pixel rows (joined to the last
//      column) and saves them in ytab. Then the five time labels under
//      the chart are worked out.
//   2. Scan, while the screen is drawn: for each pixel, read ytab for
//      that column and check if the pixel row is on the line. No math here.
//
// chart_on is 1 when this pixel belongs to the chart; top then shows
// chart_rgb instead of the screen behind it. Both change on pixel_tick.
// The line is 2 pixels thick: green if the window ends at or above where
// it starts, red if it ends lower.
//
// Moving average: in pass 2, each column also reads the data at the times
// of the 15 columns before it (also left of the chart's edge) and draws the
// average of those 16 as a thin amber line under the price line. So it
// smooths over 16 columns in every view: 16 minutes on 1D, about 74 seconds
// on 30m. It is only drawn where all 16 have a price.
module chart_view #(
    parameter X0     = 80,     // left edge of the chart (pixels)
    parameter PLOT_W = 390,    // columns
    parameter Y_TOP  = 200,    // top edge
    parameter Y_BOT  = 447     // bottom edge
    )(
    input             clk,
    input             rst,
    input      [1:0]  sel_index,      // which index to show
    input      [2:0]  range,          // 0 1m, 1 5m, 2 30m, 3 1h, 4 5h, 5 1D
    // From vga_sync
    input             pixel_tick,
    input      [9:0]  x,
    input      [9:0]  y,
    // From chart_history (for sel_index)
    input             meta_has,
    input      [8:0]  meta_first,
    input      [8:0]  meta_last,
    input      [14:0] meta_first_s,
    input      [14:0] meta_last_s,
    output reg [10:0] hist_addr,      // {index, minute}
    input      [31:0] hist_data,      // close of that minute
    output reg [12:0] sec_addr,       // {index, second mod 2048}
    input      [35:0] sec_data,       // {tag, price}
    // To the screen
    output reg        chart_on,
    output reg [11:0] chart_rgb,
    output reg [31:0] axis_hi,        // cents at the top edge
    output reg [31:0] axis_lo,        // cents at the bottom edge
    output reg        has_data,       // the window has at least one price
    output reg [84:0] labels,         // 5 times under the chart, left to right: {hh5, mm6, ss6} each
    output reg        label_secs      // 1 = show the labels as HH:MM:SS (the second views)
    );

    localparam PLOT_H    = Y_BOT - Y_TOP;
    localparam MIN_RANGE = 10;              // at least 10 cents tall

    localparam [11:0] UP     = 12'h2C9;    // green, as on the V11 screen
    localparam [11:0] DOWN   = 12'hF67;    // red
    localparam [11:0] AVG    = 12'hFD5;    // amber, the moving average
    localparam MA_N          = 16;         // points in the moving average (a power of 2)

    // Rows to draw for each column:
    // {average: valid, low row, high row, price: valid, low row, high row}
    reg [37:0] ytab [0:511];
    reg [37:0] ytab_q = 0;
    reg [18:0] ytab_prev = 0;    // the column to the left, for the 2-pixel pen
    integer yi;
    initial for (yi = 0; yi < 512; yi = yi + 1) ytab[yi] = 0;

    initial begin
        chart_on   = 0;
        chart_rgb  = 0;
        axis_hi    = 0;
        axis_lo    = 0;
        has_data   = 0;
        hist_addr  = 0;
        sec_addr   = 0;
        labels     = 0;
        label_secs = 0;
    end

    // Part 1: prep, between frames

    // Divider for the scale: pixel rows per cent, times 65536
    reg         div_start = 0;
    reg  [31:0] div_den = 1;
    wire [31:0] div_num = PLOT_H << 16;
    wire [31:0] div_q;
    wire        div_done;
    udiv dv0(clk, rst, div_start, div_num, div_den, div_q, div_done);

    // States
    localparam P_IDLE  = 5'd0;
    localparam P_SETUP = 5'd1;
    localparam P_ADDR  = 5'd2;     // both passes: put out this column's address
    localparam P_WAIT  = 5'd3;
    localparam P_LOAD  = 5'd4;
    localparam P_MINMAX= 5'd5;     // pass 1
    localparam P_RANGE = 5'd6;
    localparam P_DIV   = 5'd7;
    localparam P_C1    = 5'd8;     // pass 2: price to pixel row
    localparam P_C2    = 5'd9;
    localparam P_C3    = 5'd10;
    localparam P_C4    = 5'd11;
    localparam P_WRITE = 5'd12;
    localparam P_NEXT  = 5'd13;
    localparam P_LABEL = 5'd14;    // the five time labels
    localparam P_HH    = 5'd15;
    localparam P_MM    = 5'd16;
    localparam P_DIVWAIT = 5'd17;
    localparam P_MA_ADDR = 5'd18;  // pass 2: the 15 points before this column
    localparam P_MA_WAIT = 5'd19;
    localparam P_MA_LOAD = 5'd20;

    reg [4:0]  pstate = P_IDLE;
    reg        vblank_prev = 0;
    wire       vblank = (y >= 480);

    reg [1:0]  psel = 0;
    reg [2:0]  prange = 5;
    reg        has = 0;
    reg        use_sec = 0;              // 1 = this view uses the seconds memory
    reg signed [17:0] first = 0, last = 0;
    reg signed [17:0] t0 = 0;            // time of column 0 (minutes or seconds)
    reg [11:0] span = 390;               // window length (minutes or seconds)
    reg [31:0] step = 65536;             // span / PLOT_W, times 65536
    reg [31:0] acc = 0;                  // column * step
    reg [8:0]  c = 0;                    // column
    reg        pass2 = 0;
    reg signed [17:0] t = 0;             // time of this column
    reg signed [17:0] ta = 0;            // time being read (this column, or one before it)

    reg [31:0] wmin = 0, wmax = 0;       // the window's low and high
    reg        any = 0;                  // the window has data
    reg [31:0] wfirst = 0, wlast = 0;    // the window's first and last price
    reg        up = 1;                   // line color: 1 green, 0 red
    reg [31:0] lo = 0, hi = 0, scale = 0;

    // This column's price, and the steps that turn it into a pixel row
    reg        v_ok = 0;
    reg [31:0] v = 0;
    reg        over = 0, under = 0;
    reg [31:0] d = 0;
    reg [55:0] prod1 = 0, prod = 0;
    reg [8:0]  yv = 0;

    // The last column, to join the line
    reg        prev_ok = 0;
    reg [8:0]  prev_y = 0;

    // Moving average of this column: the sum of its points and how many
    reg [3:0]  mk = 0;                   // which column before this one
    reg signed [33:0] accm = 0;          // that column's acc (below 0 left of the chart)
    reg [35:0] msum = 0;
    reg [4:0]  mcount = 0;
    reg        conv_ma = 0;              // 1 = the price-to-row steps are doing the average
    reg        ma_out = 0;               // the average is above or below the chart
    reg        ma_ok = 0;
    reg [8:0]  ym = 0;                   // its pixel row
    reg        prev_ma_ok = 0;
    reg [8:0]  prev_ma_y = 0;
    wire [31:0] ma_val = msum[35:4];     // sum / 16
    wire [31:0] cv     = conv_ma ? ma_val : v;   // the value the steps work on
    wire signed [33:0] accm_t = accm >>> 16;
    wire signed [17:0] t_ma   = t0 + accm_t[17:0];   // that column's time

    // Labels: time of day in seconds, turned into hh, mm, ss
    reg [2:0]  k = 0;
    reg [16:0] tod = 0;
    reg [4:0]  lh = 0;
    reg [5:0]  lm = 0;

    // Range with padding, from the window's low and high
    wire [31:0] real_rng = wmax - wmin;
    wire [31:0] rng      = (real_rng < MIN_RANGE) ? MIN_RANGE : real_rng;
    wire [31:0] pad      = rng >> 3;
    wire [31:0] half     = (rng - real_rng) >> 1;
    wire [31:0] below    = pad + half;

    // This column's time, and whether there is data for it
    wire signed [17:0] t_col = t0 + $signed({1'b0, acc[31:16]});
    wire        t_in   = has && (ta >= first) && (ta <= last);
    wire [31:0] data_now = use_sec ? sec_data[31:0] : hist_data;
    wire        data_ok  = t_in && (!use_sec || sec_data[35:32] == ta[14:11]);

    // Label k's time in the window: t0 + k * span / 4
    wire [17:0] kspan = {15'b0, k} * {6'b0, span};
    wire signed [17:0] t_label = t0 + $signed({2'b0, kspan[17:2]});
    wire signed [18:0] tod_label = use_sec ? 19'sd34200 + t_label            // 9:30:00 in seconds
                                           : (19'sd570 + t_label) * 60;      // minutes to seconds

    always @(posedge clk) begin
        div_start   <= 0;
        vblank_prev <= vblank;

        if (rst)
            pstate <= P_IDLE;
        else begin
            case (pstate)
                P_IDLE: begin
                    if (vblank && !vblank_prev) begin   // a frame just ended
                        psel   <= sel_index;
                        prange <= range;
                        has    <= meta_has;
                        pstate <= P_SETUP;
                    end
                end

                // The window for this range
                P_SETUP: begin
                    use_sec <= (prange <= 2);
                    first   <= (prange <= 2) ? $signed({3'b0, meta_first_s}) : $signed({9'b0, meta_first});
                    last    <= (prange <= 2) ? $signed({3'b0, meta_last_s})  : $signed({9'b0, meta_last});
                    case (prange)
                        3'd0: begin span <= 60;   step <= 32'd10082;  t0 <= $signed({3'b0, meta_last_s}) - 59;   end
                        3'd1: begin span <= 300;  step <= 32'd50412;  t0 <= $signed({3'b0, meta_last_s}) - 299;  end
                        3'd2: begin span <= 1800; step <= 32'd302474; t0 <= $signed({3'b0, meta_last_s}) - 1799; end
                        3'd3: begin span <= 60;   step <= 32'd10082;  t0 <= $signed({9'b0, meta_last}) - 59;     end
                        3'd4: begin span <= 300;  step <= 32'd50412;  t0 <= $signed({9'b0, meta_last}) - 299;    end
                        default: begin span <= 390; step <= 32'd65536; t0 <= 0; end
                    endcase
                    c       <= 0;
                    acc     <= 0;
                    pass2   <= 0;
                    any     <= 0;
                    wmin    <= 32'hFFFF_FFFF;
                    wmax    <= 0;
                    pstate  <= P_ADDR;
                end

                P_ADDR: begin
                    t         <= t_col;
                    ta        <= t_col;
                    hist_addr <= {psel, t_col[8:0]};
                    sec_addr  <= {psel, t_col[10:0]};
                    pstate    <= P_WAIT;
                end

                P_WAIT: pstate <= P_LOAD;               // memory answers next clock

                P_LOAD: begin
                    v      <= data_now;
                    v_ok   <= data_ok;
                    msum   <= data_ok ? {4'b0, data_now} : 36'd0;
                    mcount <= data_ok ? 5'd1 : 5'd0;
                    mk     <= 1;
                    accm   <= $signed({2'b0, acc}) - $signed({2'b0, step});
                    pstate <= pass2 ? P_MA_ADDR : P_MINMAX;
                end

                // Moving average: read the 15 columns before this one
                P_MA_ADDR: begin
                    ta        <= t_ma;
                    hist_addr <= {psel, t_ma[8:0]};
                    sec_addr  <= {psel, t_ma[10:0]};
                    pstate    <= P_MA_WAIT;
                end

                P_MA_WAIT: pstate <= P_MA_LOAD;         // memory answers next clock

                P_MA_LOAD: begin
                    if (data_ok) begin
                        msum   <= msum + data_now;
                        mcount <= mcount + 1'b1;
                    end
                    mk     <= mk + 1'b1;
                    accm   <= accm - $signed({2'b0, step});
                    pstate <= (mk == MA_N - 1) ? P_C1 : P_MA_ADDR;
                end

                // Pass 1: low and high of the window
                P_MINMAX: begin
                    if (v_ok) begin
                        any <= 1;
                        if (!any) wfirst <= v;
                        wlast <= v;
                        if (v < wmin) wmin <= v;
                        if (v > wmax) wmax <= v;
                    end
                    pstate <= P_NEXT;
                end

                P_RANGE: begin
                    if (!any) begin
                        wmin <= 0;
                        wmax <= 0;
                    end
                    pstate <= P_DIV;
                end

                // Scale: start the divider, then wait for it
                P_DIV: begin
                    lo        <= (wmin > below) ? wmin - below : 32'd0;
                    hi        <= ((wmin > below) ? wmin - below : 32'd0) + rng + {pad, 1'b0};
                    div_den   <= rng + {pad, 1'b0};
                    div_start <= 1;
                    pstate    <= P_DIVWAIT;
                end

                // Price to pixel row: row = Y_BOT - (v - lo) * scale / 65536,
                // pinned to the top or bottom edge if v is outside the chart.
                // Then the same steps again for the average (conv_ma = 1),
                // which is not drawn if it is outside the chart.
                P_C1: begin
                    over   <= (cv >= hi);
                    under  <= (cv <= lo);
                    ma_out <= (cv > hi) || (cv < lo);
                    d      <= cv - lo;
                    pstate <= P_C2;
                end

                P_C2: begin
                    prod1  <= d * scale[23:0];
                    pstate <= P_C3;
                end

                P_C3: begin
                    prod   <= prod1;
                    pstate <= P_C4;
                end

                P_C4: begin
                    if (!conv_ma) begin
                        yv      <= over ? Y_TOP : under ? Y_BOT : Y_BOT - prod[24:16];
                        conv_ma <= 1;
                        pstate  <= P_C1;
                    end
                    else begin
                        ym      <= over ? Y_TOP : under ? Y_BOT : Y_BOT - prod[24:16];
                        ma_ok   <= v_ok && (mcount == MA_N) && !ma_out;
                        conv_ma <= 0;
                        pstate  <= P_WRITE;
                    end
                end

                P_WRITE: begin
                    // Join each line to the last column with a vertical run
                    ytab[c] <= {(prev_ma_ok && ma_ok) ? {1'b1, (ym < prev_ma_y) ? {ym, prev_ma_y} : {prev_ma_y, ym}}
                                                      : {ma_ok, ym, ym},
                                (prev_ok && v_ok)     ? {1'b1, (yv < prev_y) ? {yv, prev_y} : {prev_y, yv}}
                                                      : {v_ok, yv, yv}};
                    prev_ok    <= v_ok;
                    prev_y     <= yv;
                    prev_ma_ok <= ma_ok;
                    prev_ma_y  <= ym;
                    pstate     <= P_NEXT;
                end

                // Next column, next pass, or done
                P_NEXT: begin
                    if (c == PLOT_W - 1) begin
                        c   <= 0;
                        acc <= 0;
                        if (!pass2) begin
                            pass2  <= 1;
                            pstate <= P_RANGE;
                        end
                        else begin
                            k      <= 0;
                            pstate <= P_LABEL;
                        end
                    end
                    else begin
                        c      <= c + 1;
                        acc    <= acc + step;
                        pstate <= P_ADDR;
                    end
                end

                // Labels: time of day for label k, then hours and minutes by subtracting
                P_LABEL: begin
                    tod    <= (tod_label < 0) ? 17'd0 : tod_label[16:0];
                    lh     <= 0;
                    lm     <= 0;
                    pstate <= P_HH;
                end

                P_HH: begin
                    if (tod >= 3600) begin
                        tod <= tod - 3600;
                        lh  <= lh + 1;
                    end
                    else
                        pstate <= P_MM;
                end

                P_MM: begin
                    if (tod >= 60) begin
                        tod <= tod - 60;
                        lm  <= lm + 1;
                    end
                    else begin
                        labels[17*k +: 17] <= {lh, lm, tod[5:0]};
                        if (k == 4) begin
                            label_secs <= use_sec;
                            pstate     <= P_IDLE;
                        end
                        else begin
                            k      <= k + 1;
                            pstate <= P_LABEL;
                        end
                    end
                end

                P_DIVWAIT: begin
                    if (div_done) begin
                        scale   <= div_q;
                        axis_hi <= hi;
                        axis_lo <= lo;
                        has_data <= any;
                        up      <= (wlast >= wfirst);
                        prev_ok <= 0;
                        prev_ma_ok <= 0;
                        conv_ma <= 0;
                        pstate  <= P_ADDR;
                    end
                end

                default: pstate <= P_IDLE;
            endcase
        end
    end

    // Part 2: scan, while the screen is drawn

    // Read this column's rows (x is steady for 4 clocks)
    wire [9:0] col = x - X0;
    always @(posedge clk) begin
        ytab_q <= ytab[col[8:0]];
        if (pixel_tick)
            ytab_prev <= (col == 0) ? 19'd0 : ytab_q[18:0];   // x moves on now
    end

    wire in_plot  = (x >= X0) && (x < X0 + PLOT_W) && (y >= Y_TOP) && (y <= Y_BOT);
    // 2 x 2 pen: this column or the one to the left, this row or the one above
    wire on_cur   = ytab_q[18]    && (y >= ytab_q[17:9])    && (y <= ytab_q[8:0] + 1'b1);
    wire on_prev  = ytab_prev[18] && (y >= ytab_prev[17:9]) && (y <= ytab_prev[8:0] + 1'b1);
    wire on_line  = on_cur || on_prev;
    // The average is 1 pixel wide
    wire on_ma    = ytab_q[37] && (y >= ytab_q[36:28]) && (y <= ytab_q[27:19]);

    // Pick the color: the price line on top of the average (the V11 screen has the grid)
    always @(posedge clk) begin
        if (rst) begin
            chart_on  <= 0;
            chart_rgb <= 0;
        end
        else if (pixel_tick) begin
            chart_on <= in_plot && (on_line || on_ma);
            chart_rgb <= on_line ? (up ? UP : DOWN) : AVG;
        end
    end

endmodule
