Stock_Market_Clock.v

module market_clock (
    input wire clk,              // Nexys A7 100 MHz clock
    input wire reset,

    // Set current New York time
    input wire set_time,
    input wire [4:0] set_hour,
    input wire [5:0] set_minute,
    input wire [5:0] set_second,
    input wire [2:0] set_day,     // 0=Mon, 1=Tue, ..., 6=Sun

    // Clock outputs
    output reg [4:0] hour,
    output reg [5:0] minute,
    output reg [5:0] second,
    output reg [2:0] day,

    // Market outputs
    output reg [1:0] market_status,
    output reg [6:0] countdown_hours,
    output reg [5:0] countdown_minutes,
    output reg [5:0] countdown_seconds
);

    // Market status:
    // 00 = CLOSED
    // 01 = OPEN
    // 10 = OPENS SOON

    localparam CLOSED     = 2'b00;
    localparam OPEN       = 2'b01;
    localparam OPENS_SOON = 2'b10;

    localparam integer CLOCK_FREQ = 100_000_000;

    // NYSE regular trading hours in seconds
    localparam integer MARKET_OPEN  = 9*3600 + 30*60;
    localparam integer MARKET_CLOSE = 16*3600;

    // Clock divider
    reg [26:0] clock_counter = 0;

    wire one_second;

    assign one_second = (clock_counter == CLOCK_FREQ - 1);

    always @(posedge clk) begin
        if (reset || set_time)
            clock_counter <= 0;
        else if (one_second)
            clock_counter <= 0;
        else
            clock_counter <= clock_counter + 1'b1;
    end

    // Timekeeping
    always @(posedge clk) begin
        if (reset) begin
            hour   <= 9;
            minute <= 0;
            second <= 0;
            day    <= 0;
        end
        else if (set_time) begin
            hour   <= set_hour;
            minute <= set_minute;
            second <= set_second;
            day    <= set_day;
        end
        else if (one_second) begin
            if (second == 59) begin
                second <= 0;

                if (minute == 59) begin
                    minute <= 0;

                    if (hour == 23) begin
                        hour <= 0;

                        if (day == 6)
                            day <= 0;
                        else
                            day <= day + 1'b1;
                    end
                    else
                        hour <= hour + 1'b1;
                end
                else
                    minute <= minute + 1'b1;
            end
            else
                second <= second + 1'b1;
        end
    end

    // Market status and countdown
    integer current_seconds;
    integer remaining_seconds;
    integer days_until_open;

    always @(*) begin

        current_seconds =
            hour * 3600 + minute * 60 + second;

        remaining_seconds = 0;
        days_until_open = 0;
        market_status = CLOSED;

        if (day <= 4 &&
            current_seconds >= MARKET_OPEN &&
            current_seconds < MARKET_CLOSE) begin

            // Market currently open
            market_status = OPEN;

            remaining_seconds =
                MARKET_CLOSE - current_seconds;

        end
        else begin

            // Find next market opening
            if (day <= 4 && current_seconds < MARKET_OPEN) begin
                days_until_open = 0;
            end
            else if (day <= 3) begin
                days_until_open = 1;
            end
            else if (day == 4) begin
                days_until_open = 3;
            end
            else if (day == 5) begin
                days_until_open = 2;
            end
            else begin
                days_until_open = 1;
            end

            remaining_seconds =
                days_until_open * 86400
                + MARKET_OPEN
                - current_seconds;

            if (remaining_seconds <= 3600)
                market_status = OPENS_SOON;
            else
                market_status = CLOSED;
        end

        countdown_hours =
            remaining_seconds / 3600;

        countdown_minutes =
            (remaining_seconds % 3600) / 60;

        countdown_seconds =
            remaining_seconds % 60;
    end

endmodule

