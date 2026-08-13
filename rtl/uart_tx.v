// uart_tx.v
// Byte-level UART transmitter skeleton -- sends ONE byte per `start` pulse:
// 1 start bit (low) -> 8 data bits (LSB-first) -> 1 stop bit (high).
//
// This is the small, reusable building block. A separate frame-level
// sequencer (not this module) is responsible for feeding it one byte at a
// time, in order, to send a full multi-byte payload (e.g. the 16-byte
// ciphertext) -- same two-layer split as aes128_core reusing add_round_key
// once per round rather than unrolling everything.
//
// Parameters make this reusable on any clock/baud combination -- see the
// CLK_FREQ_HZ/BAUD_RATE discussion: DIVISOR is computed once at
// elaboration time from the two parameters, not recomputed in hardware.

module uart_tx #(
    parameter CLK_FREQ_HZ = 100_000_000,
    parameter BAUD_RATE   = 115200
) (
    input  wire       clk,
    input  wire       rst_n,

    input  wire        start,     // pulse high for 1 cycle to begin sending `data_in`
    input  wire [7:0]  data_in,   // byte to transmit, latched on `start`

    output wire        tx_line,   // serial output -- idles high
    output wire        busy       // high while a byte is currently being sent
);

    // Cycles per bit-period, computed once at compile time (see project
    // notes: this is NOT a runtime divider, just constant folding).
    localparam integer DIVISOR = CLK_FREQ_HZ / BAUD_RATE;

    // TODO: FSM states. Suggested shape:
    //   IDLE      -- tx_line held high, waiting for `start`
    //   START_BIT -- drive tx_line low for one DIVISOR-length bit period
    //   DATA_BITS -- shift out 8 bits of the latched byte, LSB-first,
    //                one bit per DIVISOR-length period
    //   STOP_BIT  -- drive tx_line high for one DIVISOR-length bit period
    localparam [1:0] IDLE      = 2'd0;
    localparam [1:0] START_BIT = 2'd1;
    localparam [1:0] DATA_BITS = 2'd2;
    localparam [1:0] STOP_BIT  = 2'd3;

    // TODO: state register
    // reg [1:0] state;
    reg [1:0] state, nstate; // 3 bits to hold 4 states, plus one unused value

    // TODO: baud-rate tick counter -- counts 0..DIVISOR-1, wraps every bit
    // period. This is what paces every state transition below.
    reg [$clog2(DIVISOR)-1:0] tick_count;

    // TODO: bit index within the current byte (0..7), tracks how many of
    // the 8 data bits have been shifted out so far.
    reg [2:0] bit_index;

    // TODO: shift register holding the byte currently being sent. Loaded
    // from data_in on `start`, shifted right by one each data bit sent
    // (so bit 0 -- the LSB -- is always the next bit to go out).
    reg [7:0] shift_reg;

    // TODO: registered output driving tx_line (idle high, low during
    // START_BIT, whatever bit is currently in shift_reg[0] during
    // DATA_BITS, high during STOP_BIT).
    reg tx_line_reg;
    assign tx_line = tx_line_reg;

    // TODO: busy should be high any time state != IDLE.
    assign busy = (state != IDLE);

    always@(*) begin
        nstate = state; // default: stay in the same state
        case (state)
            IDLE: begin
                if (start) nstate = START_BIT;
            end
            START_BIT: begin
                if (tick_count == DIVISOR-1) nstate = DATA_BITS;
            end
            DATA_BITS: begin
                if (tick_count == DIVISOR-1 && bit_index == 3'd7) nstate = STOP_BIT;
            end
            STOP_BIT: begin
                if (tick_count == DIVISOR-1) nstate = IDLE;
            end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else begin
            state <= nstate;
        end
    end 

    // TODO: main sequential block -- on each clk edge:
    //   - in IDLE: if `start`, latch data_in into shift_reg, reset
    //     tick_count/bit_index, move to START_BIT
    //   - in any active state: increment tick_count each cycle; when it
    //     reaches DIVISOR-1, reset it to 0 and advance to the next state
    //     (or next bit, within DATA_BITS)
    //   - in DATA_BITS specifically: each time a bit period completes,
    //     shift shift_reg right by 1 and increment bit_index; after the
    //     8th bit, move to STOP_BIT instead of staying in DATA_BITS
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tick_count <= 0;
            bit_index <= 0;
            shift_reg <= 8'd0;
            tx_line_reg <= 1'b1; // idle high
        end else begin
            case (state)
                IDLE: begin
                    tick_count <= 0;
                    bit_index <= 0;
                    tx_line_reg <= 1'b1; // idle high
                    if (start) begin
                        shift_reg <= data_in;
                    end
                end
                START_BIT: begin
                    // drive tx_line low for one bit period
                    tx_line_reg <= 1'b0;
                    if (tick_count == DIVISOR-1) begin
                        tick_count <= 0;
                    end else begin
                        tick_count <= tick_count + 1;
                    end
                end
                DATA_BITS: begin
                    // drive tx_line with the current bit from shift_reg
                    tx_line_reg <= shift_reg[0];
                    if (tick_count == DIVISOR-1) begin
                        tick_count <= 0;
                        shift_reg <= shift_reg >> 1; // shift right to get next bit
                        bit_index <= bit_index + 1;
                    end else begin
                        tick_count <= tick_count + 1;
                    end
                end
                STOP_BIT: begin
                    // drive tx_line high for one bit period
                    bit_index <= 0; // reset bit index for next byte
                    tx_line_reg <= 1'b1;
                    if (tick_count == DIVISOR-1) begin
                        tick_count <= 0;
                    end else begin
                        tick_count <= tick_count + 1;
                    end
                end
            default: begin
                    tick_count <= 0;
                    bit_index <= 0;
                    tx_line_reg <= 1'b1; // idle high
                end
            endcase
        end
    end


endmodule
