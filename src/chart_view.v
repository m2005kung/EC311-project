`timescale 1ns / 1ps

// Draws the price chart of the selected index on the VGA screen.
// One column per minute: 390 columns for 9:30 to 15:59. The chart scales
// itself to the day's low and high, with a little room above and below.
//
// It works in two parts:
//   1. Prep, while the screen is blank between frames (y 480-524): for
//      every column, read the close from chart_history and work out its
//      pixel row. Save the rows to draw (joined to the last column) in ytab.
//   2. Scan, while the screen is drawn: for each pixel, read ytab for
//      that column and check if the pixel row is on the line. No math here.
//
// chart_on is 1 when this pixel belongs to the chart; top then shows
// chart_rgb instead of the text. Both change on pixel_tick, in step with
// vga_text. axis_hi and axis_lo are the prices at the top and bottom of
// the chart, for the labels in screen_layout.
module chart_view #(
    parameter X0     = 80,     // left edge of the chart (pixels)
    parameter PLOT_W = 390,    // one column per minute
    parameter Y_TOP  = 200,    // top edge
    parameter Y_BOT  = 447,    // bottom edge
    parameter DRAW_GRID = 1    // 0 = only the price line (the V11 screen has its own grid)
    )(
    input             clk,
    input             rst,
    input      [1:0]  sel_index,      // which index to show
    // From vga_sync
    input             pixel_tick,
    input      [9:0]  x,
    input      [9:0]  y,
    // From chart_history (for sel_index)
    input             meta_has,
    input      [8:0]  meta_first,
    input      [8:0]  meta_last,
    input      [31:0] meta_min,
    input      [31:0] meta_max,
    output reg [10:0] hist_addr,      // {index, minute}
    input      [31:0] hist_data,      // close of that minute
    // To the screen
    output reg        chart_on,
    output reg [11:0] chart_rgb,
    output reg [31:0] axis_hi,        // cents at the top edge
    output reg [31:0] axis_lo         // cents at the bottom edge
    );

    localparam PLOT_H    = Y_BOT - Y_TOP;   // 247
    localparam MIN_RANGE = 40;              // at least 40 cents tall

    localparam [11:0] WHITE  = 12'hFFF;
    localparam [11:0] BORDER = 12'h666;
    localparam [11:0] GRID   = 12'h333;

    // Rows to draw for each column: {valid, low row, high row}
    reg [18:0] ytab [0:511];
    reg [18:0] ytab_q = 0;

    initial begin
        chart_on  = 0;
        chart_rgb = 0;
        axis_hi   = 0;
        axis_lo   = 0;
        hist_addr = 0;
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
    reg [31:0] dmin = 0, dmax = 0;
    reg [31:0] lo = 0, hi = 0, scale = 0;
    reg [8:0]  c = 0;                 // column (minute)

    // This column's close, and the steps that turn it into a pixel row
    reg [31:0] v = 0;
    reg        over = 0, under = 0;
    reg [31:0] d = 0;
    reg [55:0] prod1 = 0, prod = 0;
    reg [8:0]  yv = 0;

    // The last column, to join the line
    reg        prev_ok = 0;
    reg [8:0]  prev_y = 0;

    // Range with padding, from the latched day low and high
    wire [31:0] real_rng = dmax - dmin;
    wire [31:0] rng      = (real_rng < MIN_RANGE) ? MIN_RANGE : real_rng;
    wire [31:0] pad      = rng >> 3;
    wire [31:0] half     = (rng - real_rng) >> 1;
    wire [31:0] below    = pad + half;

    // This column has data
    wire col_ok = has && (c >= first) && (c <= last);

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
                        has    <= meta_has;
                        first  <= meta_first;
                        last   <= meta_last;
                        dmin   <= meta_has ? meta_min : 32'd0;
                        dmax   <= meta_has ? meta_max : 32'd0;
                        pstate <= P_RANGE;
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
                        scale   <= div_q;
                        axis_hi <= hi;
                        axis_lo <= lo;
                        c       <= 0;
                        prev_ok <= 0;
                        pstate  <= P_ADDR;
                    end
                end

                P_ADDR: begin
                    hist_addr <= {psel, c};
                    pstate    <= P_WAIT;
                end

                P_WAIT: pstate <= P_LOAD;               // memory answers next clock

                P_LOAD: begin
                    v      <= hist_data;
                    pstate <= P_C1;
                end

                // Price to pixel row: row = Y_BOT - (v - lo) * scale / 65536,
                // pinned to the top or bottom edge if v is outside the chart
                P_C1: begin
                    over   <= (v >= hi);
                    under  <= (v <= lo);
                    d      <= v - lo;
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
                    yv     <= over ? Y_TOP : under ? Y_BOT : Y_BOT - prod[24:16];
                    pstate <= P_WRITE;
                end

                P_WRITE: begin
                    // Join this column to the last one with a vertical run
                    if (prev_ok)
                        ytab[c] <= {col_ok, (yv < prev_y) ? {yv, prev_y} : {prev_y, yv}};
                    else
                        ytab[c] <= {col_ok, yv, yv};
                    prev_ok <= col_ok;
                    prev_y  <= yv;

                    if (c == PLOT_W - 1)
                        pstate <= P_IDLE;
                    else begin
                        c      <= c + 1;
                        pstate <= P_ADDR;
                    end
                end

                default: pstate <= P_IDLE;
            endcase
        end
    end

    // Part 2: scan, while the screen is drawn

    // Read this column's rows (x is steady for 4 clocks, like the font ROM)
    wire [9:0] col = x - X0;
    always @(posedge clk)
        ytab_q <= ytab[col[8:0]];

    wire in_plot  = (x >= X0) && (x < X0 + PLOT_W) && (y >= Y_TOP) && (y <= Y_BOT);
    wire on_edge  = (x == X0) || (x == X0 + PLOT_W - 1) || (y == Y_TOP) || (y == Y_BOT);
    wire [9:0] dy = y - Y_TOP;
    wire on_hgrid = ((dy == 62) || (dy == 124) || (dy == 185)) && (x[2] == 0);
    wire on_vgrid = ((col == 60) || (col == 120) || (col == 180) || (col == 240) ||
                     (col == 300) || (col == 360)) && (y[2] == 0);
    wire on_line  = ytab_q[18] && (y >= ytab_q[17:9]) && (y <= ytab_q[8:0]);

    // Pick the color: the price line on top, then the border and the grid
    always @(posedge clk) begin
        if (rst) begin
            chart_on  <= 0;
            chart_rgb <= 0;
        end
        else if (pixel_tick) begin
            chart_on <= in_plot && (on_line || (DRAW_GRID && (on_edge || on_hgrid || on_vgrid)));
            if (on_line)
                chart_rgb <= WHITE;
            else if (on_edge)
                chart_rgb <= BORDER;
            else
                chart_rgb <= GRID;
        end
    end

endmodule
