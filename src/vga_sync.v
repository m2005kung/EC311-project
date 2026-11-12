`timescale 1ns / 1ps
// vga_sync: timing for 640x480 at 60 Hz VGA.
// The pixel clock is 25 MHz: pixel_tick is high one cycle in four of the
// 100 MHz board clock. Change PIXEL_DIV if the board clock is different.
//
// Outputs: pixel_tick   one-cycle pulse for each pixel
//          video_on     1 when (x, y) is in the visible 640x480 area
//          hsync, vsync sync pulses (active low for this mode)
//          x, y         the current pixel position (x 0-799, y 0-524)

module vga_sync #(
    parameter PIXEL_DIV = 4
) (
    input  wire       clk,
    input  wire       rst,
    output reg        pixel_tick,
    output wire       video_on,
    output wire       hsync,
    output wire       vsync,
    output reg  [9:0] x,
    output reg  [9:0] y
);

    // Horizontal timing, in pixels
    localparam H_VISIBLE = 640;
    localparam H_FRONT   = 16;
    localparam H_SYNC    = 96;
    localparam H_BACK    = 48;
    localparam H_TOTAL   = H_VISIBLE + H_FRONT + H_SYNC + H_BACK;  // 800

    // Vertical timing, in lines
    localparam V_VISIBLE = 480;
    localparam V_FRONT   = 10;
    localparam V_SYNC    = 2;
    localparam V_BACK    = 33;
    localparam V_TOTAL   = V_VISIBLE + V_FRONT + V_SYNC + V_BACK;  // 525

    reg [$clog2(PIXEL_DIV)-1:0] div_count;

    // ---------- Pixel tick and x, y counters ----------
    //   1. pixel_tick: high one cycle in PIXEL_DIV.
    //   2. On pixel_tick: add one to x; at H_TOTAL - 1, set x to 0 and add one
    //      to y; at V_TOTAL - 1, set y to 0.
    always @(posedge clk) begin
        if (rst) begin
            div_count  <= 0;
            pixel_tick <= 1'b0;
            x          <= 10'd0;
            y          <= 10'd0;
        end else begin
            if (div_count == PIXEL_DIV - 1) begin
                div_count  <= 0;
                pixel_tick <= 1'b1;
            end else begin
                div_count  <= div_count + 1'b1;
                pixel_tick <= 1'b0;
            end

            if (pixel_tick) begin
                if (x == H_TOTAL - 1) begin
                    x <= 10'd0;
                    y <= (y == V_TOTAL - 1) ? 10'd0 : y + 1'b1;
                end else
                    x <= x + 1'b1;
            end
        end
    end

    // ---------- Visible area and sync pulses ----------
    //   hsync is low when x is in [H_VISIBLE + H_FRONT, H_VISIBLE + H_FRONT + H_SYNC).
    //   vsync is low when y is in [V_VISIBLE + V_FRONT, V_VISIBLE + V_FRONT + V_SYNC).
    assign video_on = (x < H_VISIBLE) && (y < V_VISIBLE);
    assign hsync    = ~((x >= H_VISIBLE + H_FRONT) && (x < H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync    = ~((y >= V_VISIBLE + V_FRONT) && (y < V_VISIBLE + V_FRONT + V_SYNC));

endmodule
