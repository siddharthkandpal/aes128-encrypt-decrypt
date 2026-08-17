// uart_rx.v
// Byte-level UART receiver: captures one start-bit -> 8 data bits ->
// stop-bit sequence on rx_line, 16x oversampled since RX doesn't control
// when data arrives (unlike TX). LSB-first, matching uart_tx's send order.

module uart_rx #(
    parameter CLK_FREQ_HZ = 100_000_000,
    parameter BAUD_RATE   = 115200
) (
    input  wire       clk,
    input  wire       rst_n,

    input  wire        rx_line,

    output wire [7:0]  data_out,
    output wire         data_valid
);

    localparam integer OVERSAMPLE    = 16;
    localparam integer TICKS_PER_BIT = CLK_FREQ_HZ / (BAUD_RATE * OVERSAMPLE);

    localparam [1:0] IDLE      = 2'd0;
    localparam [1:0] START_BIT = 2'd1;
    localparam [1:0] DATA_BITS = 2'd2;
    localparam [1:0] STOP_BIT  = 2'd3;

    reg [1:0] state, nstate;

    reg [$clog2(TICKS_PER_BIT)-1:0] tick_count;
    reg [3:0] sample_count;
    reg [2:0] bit_index;
    reg [7:0] shift_reg;
    reg       data_valid_reg;

    // Two-flop synchronizer -- rx_line is only ever read here; every other
    // read in this module uses rx_sync_1.
    reg rx_sync_0, rx_sync_1;
    always @(posedge clk) begin
        rx_sync_0 <= rx_line;
        rx_sync_1 <= rx_sync_0;
    end

    assign data_out   = shift_reg;
    assign data_valid = data_valid_reg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else begin
            state <= nstate;
        end
    end

    always @(*) begin
        nstate = state; // default: stay in the same state
        case (state)
            IDLE: begin
                if (!rx_sync_1) nstate = START_BIT; // falling edge detected
            end
            START_BIT: begin
                // half a bit period in -- confirm still low (reject glitches)
                if (sample_count == 4'd7 && tick_count == TICKS_PER_BIT-1 && !rx_sync_1)
                    nstate = DATA_BITS;
            end
            DATA_BITS: begin
                if (sample_count == 4'd15 && tick_count == TICKS_PER_BIT-1 && bit_index == 3'd7)
                    nstate = STOP_BIT;
            end
            STOP_BIT: begin
                // full period, not half -- DATA_BITS's exit already borrowed
                // the half period START_BIT donated, so this one needs to
                // run its own full period to land centered on the stop bit
                if (sample_count == 4'd15 && tick_count == TICKS_PER_BIT-1 && rx_sync_1)
                    nstate = IDLE;
            end
            default: nstate = IDLE;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tick_count     <= 0;
            sample_count   <= 0;
            bit_index      <= 0;
            shift_reg      <= 8'd0;
            data_valid_reg <= 1'b0;
        end else begin
            data_valid_reg <= 1'b0; // default: 1-cycle pulse, cleared unless set below

            case (state)
                IDLE: begin
                    tick_count   <= 0;
                    sample_count <= 0;
                    bit_index    <= 0;
                end
                START_BIT: begin
                    if (sample_count == 4'd7 && tick_count == TICKS_PER_BIT-1) begin
                        tick_count   <= 0;
                        sample_count <= 0;
                    end else if (tick_count == TICKS_PER_BIT-1) begin
                        tick_count   <= 0;
                        sample_count <= sample_count + 1;
                    end else begin
                        tick_count <= tick_count + 1;
                    end
                end
                DATA_BITS: begin
                    if (sample_count == 4'd15 && tick_count == TICKS_PER_BIT-1) begin
                        tick_count   <= 0;
                        sample_count <= 0;
                        shift_reg    <= {rx_sync_1, shift_reg[7:1]}; // shift in LSB-first
                        bit_index    <= bit_index + 1;
                    end else if (tick_count == TICKS_PER_BIT-1) begin
                        tick_count   <= 0;
                        sample_count <= sample_count + 1;
                    end else begin
                        tick_count <= tick_count + 1;
                    end
                end
                STOP_BIT: begin
                    if (sample_count == 4'd15 && tick_count == TICKS_PER_BIT-1) begin
                        tick_count     <= 0;
                        sample_count   <= 0;
                        data_valid_reg <= 1'b1; // byte complete
                    end else if (tick_count == TICKS_PER_BIT-1) begin
                        tick_count   <= 0;
                        sample_count <= sample_count + 1;
                    end else begin
                        tick_count <= tick_count + 1;
                    end
                end
                default: begin
                    tick_count   <= 0;
                    sample_count <= 0;
                    bit_index    <= 0;
                end
            endcase
        end
    end

endmodule
