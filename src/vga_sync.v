`timescale 1ns / 1ps

// VGA timing for 640x480 at 60 Hz.
// The pixel clock is 25 MHz, so pixel_tick is high one clock in four
// of the 100 MHz board clock. Change PIXEL_DIV if the board clock is different.
module vga_sync #(
    parameter PIXEL_DIV = 4   // board clocks for each pixel
    )(
    input            clk,
    input            rst,
    output reg       pixel_tick,   // one clock pulse for each pixel
    output           video_on,     // 1 when (x, y) is in the visible 640x480 area
    output           hsync,        // active low
    output           vsync,        // active low
    output reg [9:0] x,            // 0-799
    output reg [9:0] y             // 0-524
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

    // Starting values at power-up
    reg [$clog2(PIXEL_DIV)-1:0] div_count = 0;
    initial pixel_tick = 1'b0;
    initial x = 10'd0;
    initial y = 10'd0;

    // pixel_tick is high one clock in PIXEL_DIV.
    // On each pixel_tick, x goes up by one. At the end of a line x goes
    // back to 0 and y goes up by one. At the end of the frame y goes back to 0.
    always @(posedge clk) begin
        if (rst) begin
            div_count  <= 0;
            pixel_tick <= 1'b0;
            x          <= 10'd0;
            y          <= 10'd0;
        end
        else begin
            if (div_count == PIXEL_DIV - 1) begin
                div_count  <= 0;
                pixel_tick <= 1'b1;
            end
            else begin
                div_count  <= div_count + 1'b1;
                pixel_tick <= 1'b0;
            end

            if (pixel_tick) begin
                if (x == H_TOTAL - 1) begin
                    x <= 10'd0;
                    y <= (y == V_TOTAL - 1) ? 10'd0 : y + 1'b1;
                end
                else
                    x <= x + 1'b1;
            end
        end
    end

    // Visible area and sync pulses.
    // hsync is low for x from 656 to 751, vsync is low for y 490 and 491.
    assign video_on = (x < H_VISIBLE) && (y < V_VISIBLE);
    assign hsync    = ~((x >= H_VISIBLE + H_FRONT) && (x < H_VISIBLE + H_FRONT + H_SYNC));
    assign vsync    = ~((y >= V_VISIBLE + V_FRONT) && (y < V_VISIBLE + V_FRONT + V_SYNC));

endmodule
