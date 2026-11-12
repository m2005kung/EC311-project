`timescale 1ns / 1ps

// Price history for the chart, for each of the 3 indexes.
// Each new price updates the entry for the current minute of the session
// (minute 0 is 9:30, minute 389 is 15:59):
//   close     the last price in that minute
//   sma       average of the last 16 minute closes (MA16)
//   up / dn   Bollinger bands: sma + 2 and - 2 standard deviations
// and the 5-minute candle (open, high, low, close) for that minute.
// The window is 16 minutes so the average is a shift, not a divide.
// The bands are valid once there are 16 minutes of data.
// Standard deviation = sqrt(16 * sum of squares - sum * sum) / 16. This
// stays exact; rounding the mean first would make the bands far too wide.
//
// chart_view reads the two memories through the rd_* ports, and gets the
// day's first and last minute and its low and high for meta_index.
// If the clock goes back (a new replay), that index starts a new session.
// Prices must be under 2^28 cents ($2.6 million) so the sums fit.
module chart_history(
    input              clk,
    input              rst,
    input              price_update,     // one pulse from price_store
    input      [1:0]   update_index,
    input      [95:0]  prices_flat,      // [32*i +: 32] = price of index i
    input      [4:0]   hh,               // board clock
    input      [5:0]   mm,
    input              market_open,
    // Reads from chart_view (data comes one clock after the address)
    input      [10:0]  rd_hist_addr,     // {index, minute}
    output reg [128:0] rd_hist_data,     // {sma_valid, close, sma, up, dn}
    input      [8:0]   rd_cdl_addr,      // {index, 5-minute candle number}
    output reg [127:0] rd_cdl_data,      // {open, high, low, close}
    // About the day so far, for meta_index
    input      [1:0]   meta_index,
    output             meta_has,         // 1 once this index has a price today
    output     [8:0]   meta_first,       // first minute with data
    output     [8:0]   meta_last,        // latest minute with data
    output     [31:0]  meta_min,         // lowest price today
    output     [31:0]  meta_max          // highest price today
    );

    // The two memories (block RAM)
    reg [128:0] hist_mem [0:2047];
    reg [127:0] cdl_mem  [0:511];

    always @(posedge clk) begin
        rd_hist_data <= hist_mem[rd_hist_addr];
        rd_cdl_data  <= cdl_mem[rd_cdl_addr];
    end

    // What we know about each index today
    reg        has      [0:2];
    reg [8:0]  first_m  [0:2];
    reg [8:0]  last_m   [0:2];
    reg [31:0] day_min  [0:2];
    reg [31:0] day_max  [0:2];
    reg [31:0] cur      [0:2];   // close of the current minute so far
    reg [6:0]  ck       [0:2];   // current candle number
    reg [31:0] co [0:2], ch [0:2], cl [0:2], cc [0:2];   // current candle
    reg [3:0]  nfill    [0:2];   // finished minutes in the window (0-15)
    reg [3:0]  rptr     [0:2];   // next ring slot to replace (0-14)
    reg [35:0] sum15    [0:2];   // sum of the 15 finished closes
    reg [63:0] sq15     [0:2];   // sum of their squares
    reg [31:0] ring     [0:63];  // the 15 finished closes, at {index, slot}

    assign meta_has   = has[meta_index];
    assign meta_first = first_m[meta_index];
    assign meta_last  = last_m[meta_index];
    assign meta_min   = day_min[meta_index];
    assign meta_max   = day_max[meta_index];

    // Minute of the session now: hh * 60 + mm - 570
    wire [10:0] now_min = {hh, 6'b0} - {hh, 2'b0} + mm;
    wire [8:0]  minute  = now_min - 11'd570;
    // Candle number = minute / 5 (times 205 / 1024 is exact for 0-389)
    wire [16:0] m_x205  = minute * 8'd205;

    // One multiplier, with two pipeline stages (result 3 clocks after a, b)
    reg [31:0] mul_a = 0, mul_b = 0;
    reg [63:0] mul_p1 = 0, mul_p = 0;
    always @(posedge clk) begin
        mul_p1 <= mul_a * mul_b;
        mul_p  <= mul_p1;
    end

    // Square root for the standard deviation
    reg         sq_start = 0;
    reg  [63:0] sq_value = 0;
    wire [31:0] sq_root;
    wire        sq_done;
    isqrt sq0(clk, rst, sq_start, sq_value, sq_root, sq_done);

    // States
    localparam S_IDLE   = 4'd0;
    localparam S_SORT   = 4'd1;    // new session, new minute, or same minute
    localparam S_SQ_CUR = 4'd2;    // square the close that leaves the window
    localparam S_SQ_OLD = 4'd3;
    localparam S_PUSH   = 4'd4;    // move it into the window
    localparam S_SAME   = 4'd5;    // update the current minute and candle
    localparam S_SQ_P   = 4'd6;    // square the new price
    localparam S_MEAN   = 4'd7;
    localparam S_SQ_M   = 4'd8;    // square the mean
    localparam S_SQRT   = 4'd9;
    localparam S_WRITE  = 4'd10;

    reg [3:0]  state = S_IDLE;
    reg [1:0]  idx = 0;
    reg [31:0] p = 0;               // the new price
    reg [8:0]  m = 0;               // its minute
    reg [6:0]  k = 0;               // its candle
    reg [1:0]  wait_n = 0;          // clocks left for the multiplier
    reg [63:0] sq_cur = 0;
    reg [31:0] old = 0;
    reg [35:0] s16 = 0;             // sum of the 16 closes in the window
    reg [63:0] q16 = 0;             // sum of their squares (under 2^60)
    reg [31:0] mean = 0;
    reg [31:0] sd = 0;
    reg        sma_ok = 0;
    wire [3:0] slot = rptr[idx];

    // Bollinger bands from the mean and the standard deviation
    wire [31:0] two_sd = {sd[30:0], 1'b0};
    wire [31:0] band_up = mean + two_sd;
    wire [31:0] band_dn = (mean > two_sd) ? mean - two_sd : 32'd0;

    integer i;
    initial begin
        for (i = 0; i < 3; i = i + 1) begin
            has[i] = 0; first_m[i] = 0; last_m[i] = 0; day_min[i] = 0; day_max[i] = 0;
            cur[i] = 0; ck[i] = 0; co[i] = 0; ch[i] = 0; cl[i] = 0; cc[i] = 0;
            nfill[i] = 0; rptr[i] = 0; sum15[i] = 0; sq15[i] = 0;
        end
    end

    // Update the history, one step each clock
    always @(posedge clk) begin
        sq_start <= 0;
        if (wait_n != 0)
            wait_n <= wait_n - 1;

        if (rst) begin
            state <= S_IDLE;
            for (i = 0; i < 3; i = i + 1)
                has[i] <= 0;
        end
        else case (state)
            S_IDLE: begin
                if (price_update && market_open && update_index < 3) begin
                    idx   <= update_index;
                    p     <= prices_flat[32*update_index +: 32];
                    m     <= minute;
                    k     <= m_x205[16:10];
                    state <= S_SORT;
                end
            end

            S_SORT: begin
                if (!has[idx] || m < last_m[idx]) begin
                    // New session: start this index over
                    has[idx]     <= 1;
                    first_m[idx] <= m;
                    last_m[idx]  <= m;
                    day_min[idx] <= p;
                    day_max[idx] <= p;
                    cur[idx]     <= p;
                    nfill[idx]   <= 0;
                    rptr[idx]    <= 0;
                    sum15[idx]   <= 0;
                    sq15[idx]    <= 0;
                    ck[idx] <= k;
                    co[idx] <= p; ch[idx] <= p; cl[idx] <= p; cc[idx] <= p;
                    mul_a <= p; mul_b <= p; wait_n <= 3;
                    state <= S_SQ_P;
                end
                else if (m != last_m[idx]) begin
                    // New minute: the last minute's close joins the window
                    old   <= ring[{idx, slot}];
                    mul_a <= cur[idx]; mul_b <= cur[idx]; wait_n <= 3;
                    state <= S_SQ_CUR;
                end
                else
                    state <= S_SAME;
            end

            S_SQ_CUR: begin
                if (wait_n == 0) begin
                    sq_cur <= mul_p;
                    mul_a  <= old; mul_b <= old; wait_n <= 3;
                    state  <= S_SQ_OLD;
                end
            end

            S_SQ_OLD: begin
                if (wait_n == 0) begin
                    if (nfill[idx] == 15) begin
                        sum15[idx] <= sum15[idx] + cur[idx] - old;
                        sq15[idx]  <= sq15[idx] + sq_cur - mul_p;
                    end
                    else begin
                        sum15[idx] <= sum15[idx] + cur[idx];
                        sq15[idx]  <= sq15[idx] + sq_cur;
                        nfill[idx] <= nfill[idx] + 1;
                    end
                    state <= S_PUSH;
                end
            end

            S_PUSH: begin
                ring[{idx, slot}] <= cur[idx];
                rptr[idx]   <= (slot == 14) ? 4'd0 : slot + 1;
                last_m[idx] <= m;
                state       <= S_SAME;
            end

            S_SAME: begin
                // The current minute's close, the candle, and the day's range
                cur[idx] <= p;
                if (k != ck[idx]) begin
                    ck[idx] <= k;
                    co[idx] <= p; ch[idx] <= p; cl[idx] <= p; cc[idx] <= p;
                end
                else begin
                    if (p > ch[idx]) ch[idx] <= p;
                    if (p < cl[idx]) cl[idx] <= p;
                    cc[idx] <= p;
                end
                if (p < day_min[idx]) day_min[idx] <= p;
                if (p > day_max[idx]) day_max[idx] <= p;
                mul_a <= p; mul_b <= p; wait_n <= 3;
                state <= S_SQ_P;
            end

            S_SQ_P: begin
                if (wait_n == 0) begin
                    s16 <= sum15[idx] + p;
                    q16 <= sq15[idx] + mul_p;
                    state <= S_MEAN;
                end
            end

            S_MEAN: begin
                sma_ok <= (nfill[idx] == 15);
                mean   <= s16[35:4];
                mul_a  <= s16[31:0]; mul_b <= s16[31:0]; wait_n <= 3;
                state  <= S_SQ_M;
            end

            S_SQ_M: begin
                if (wait_n == 0) begin
                    // 256 * variance = 16 * sum of squares - sum * sum
                    sq_value <= ({q16[59:0], 4'b0} > mul_p) ? {q16[59:0], 4'b0} - mul_p : 64'd0;
                    sq_start <= 1;
                    state    <= S_SQRT;
                end
            end

            S_SQRT: begin
                if (sq_done) begin
                    sd    <= sq_root >> 4;      // sqrt(256 * variance) / 16
                    state <= S_WRITE;
                end
            end

            S_WRITE: begin
                hist_mem[{idx, m}] <= {sma_ok, p, mean, band_up, band_dn};
                cdl_mem[{idx, ck[idx]}] <= {co[idx], ch[idx], cl[idx], cc[idx]};
                state <= S_IDLE;
            end

            default: state <= S_IDLE;
        endcase
    end

endmodule
