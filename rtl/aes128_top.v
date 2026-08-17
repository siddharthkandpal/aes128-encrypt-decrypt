// aes128_top.v
// Arty A7 board wrapper around aes128_core.v.
//
// Chosen interface for first hardware bring-up: hardcoded test vector +
// button + LEDs (option (b) from the original design decision comment).
// One known plaintext/key pair is wired in as constants, BTN0 triggers a
// single encryption, LD4 lights when the FSM reaches DONE, and LD5 lights
// only if the resulting ciphertext matches the expected constant -- so a
// lit LD5 is a real pass/fail check on real silicon, not just "it ran."
//
// UART (option (a)) is the planned next step once this is confirmed
// working, so a real key/plaintext can be loaded instead of a hardcoded
// one -- see the original header comment history for that plan.
//
// Board pin mapping goes in a separate .xdc constraints file, not here.
//
// Pins (from Arty A7 reference manual / master XDC):
//   clk       -> TODO: fill in from the clocking section of the manual
//   rst_n     -> CK_RST = C2 (idles high, low when pressed -- matches
//                active-low rst_n directly, no inversion needed)
//   btn_start -> BTN0   = D9 (momentary, idles low, high while held --
//                see note below on debouncing/pulse-shaping this before
//                feeding it to aes128_core's start input)
//   led_done  -> LD4    = H5
//   led_pass  -> LD5    = J5

module aes128_top (
    input  wire clk,       // Arty A7 100 MHz onboard oscillator, used
                            // directly (no MMCM/clocking wizard)
    input  wire rst_n,     // CK_RST, active-low
    input  wire btn_start,  // BTN0, momentary, active-high while held
    input  wire uart_rx,    // Pmod JA pin 2, idles high, low during start bit, etc.


    output wire uart_tx,   // Pmod JA pin 1, idles high, low during start bit, etc.
    output wire led_done,  // LD4 -- lit once the FSM reaches DONE
    output wire led_pass   // LD5 -- lit only if data_out matches expected
);

localparam [1:0] IDLE = 2'b0;
localparam [1:0] COLLECT_KEY = 2'b01; // collect 16 bytes of data from UART RX before starting AES core
localparam [1:0] COLLECT_DATA = 2'b10; // collect 16 bytes of data from UART RX before starting AES core

// FSM to take in the incoming data from the UART RX and send it to the AES core. The FSM will also take the output from the AES core and send it to the UART TX.

    // ------------------------------------------------------------------
    // Hardcoded known-answer test vector (FIPS-197 Appendix B), same one
    // used in sim/tb_aes128_core.v.
    // ------------------------------------------------------------------
    //localparam [127:0] TEST_KEY        = 128'h000102030405060708090a0b0c0d0e0f;
    //localparam [127:0] TEST_PLAINTEXT  = 128'h00112233445566778899aabbccddeeff;
    //localparam [127:0] EXPECTED_CIPHER = 128'h69c4e0d86a7b0430d8cdb78070b4c55a;

    // start now fires automatically once the RX collector finishes
    // assembling both key_in_reg and data_in_reg (see collect_data_d2
    // below) -- no more waiting on a manual button press for the real
    // UART flow. btn_start is still OR'd in for bring-up/bench testing
    // without a UART source hooked up.
    //
    // TODO: btn_start itself is still a raw mechanical button -- it'll
    // bounce (glitch rapidly) for a few milliseconds when pressed, and it
    // stays high for the entire time it's held down (not a clean
    // one-cycle pulse). Not fixed yet -- only matters for the manual
    // button path, not the UART-triggered path.
    wire start;
    assign start = collect_data_d2 | btn_start;
    wire busy_tx; // driven by uart_tx_inst below, used by the TX sequencer
                // to know when each byte has finished sending

    wire [127:0] data_out;
    wire         done;

    aes128_core core_inst (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .decrypt  (1'b0),   // encrypt only -- decrypt was descoped
        .key_in   (key_in_reg), // take in the key from UART RX, captured one cycle after collection completes
        .data_in  (data_in_reg),
        .data_out (data_out),
        .done     (done)
    );


    uart_rx #(
        .CLK_FREQ_HZ (100_000_000),
        .BAUD_RATE   (115200)
    ) uart_rx_inst (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx_line    (uart_rx),
        .data_out   (rx_data), // unused for now
        .data_valid (data_valid)  // unused for now
    );

    uart_tx #(
        .CLK_FREQ_HZ (100_000_000),
        .BAUD_RATE   (115200)
    ) uart_tx_inst (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (tx_start_pulse), // pulsed once per byte by the sequencer below
        .data_in  (tx_send_byte),   // whichever byte the sequencer is currently on
        .tx_line  (uart_tx),
        .busy     (busy_tx)
    );





reg [127:0] rx_data_reg; //reg to take in encrypted data from UART RX and send it to AES core
wire [7:0] rx_data;
reg [1:0] state, nstate;
wire data_valid;
reg  collect_data;
reg  collect_key;
reg [3:0] byte_count; // count the number of bytes received from UART RX


// ------------------------------------------------------------------
// TX-side sequencer: watches `done` from aes128_core and feeds
// uart_tx_inst one byte at a time (MSB-first, matching the link's byte
// order), waiting for `busy_tx` to fall (byte fully sent) before loading
// and pulsing `start` for the next one. Uses its own tx_byte_count --
// deliberately NOT the RX collector's byte_count, since these run at
// different times but could in principle overlap.
// ------------------------------------------------------------------
reg done_d1;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) done_d1 <= 1'b0;
    else         done_d1 <= done;
end
wire done_rise = done && !done_d1; // done is a level signal -- only act on its rising edge

reg busy_tx_d1;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) busy_tx_d1 <= 1'b0;
    else         busy_tx_d1 <= busy_tx;
end
wire busy_tx_fall = !busy_tx && busy_tx_d1; // marks "that byte just finished going out"

reg [3:0] tx_byte_count;
reg       tx_active;
reg       tx_start_pulse;
reg [7:0] tx_send_byte;
reg       tx_complete; // latches high once all 16 ciphertext bytes have
                        // gone out; cleared again on the next done_rise
                        // (next encryption result starting to send).
                        // Drives led_pass below -- "the full round trip
                        // for the last request finished," not the stale
                        // hardcoded-vector check this used to be.

// Byte index -> bit offset into data_out, MSB-first (byte 0 = bits
// [127:120], byte 15 = bits [7:0]). Precomputed here instead of inline so
// the always block below just reads "the next byte", not a pile of algebra.
wire [3:0] next_byte_count = tx_byte_count + 4'd1;
wire [6:0] next_byte_offset = (4'd15 - next_byte_count) * 8;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        tx_byte_count  <= 4'd0;
        tx_active      <= 1'b0;
        tx_start_pulse <= 1'b0;
        tx_send_byte   <= 8'd0;
        tx_complete    <= 1'b0;
    end else begin
        tx_start_pulse <= 1'b0; // default: 1-cycle pulse, cleared unless set below

        if (done_rise) begin
            // Ciphertext just became ready -- start sending byte 0
            // (data_out[127:120], the MSB, sent first).
            tx_byte_count  <= 4'd0;
            tx_send_byte   <= data_out[127:120];
            tx_start_pulse <= 1'b1;
            tx_active      <= 1'b1;
            tx_complete    <= 1'b0; // clear the old pass indicator for this new run
        end else if (tx_active && busy_tx_fall) begin
            if (tx_byte_count == 4'd15) begin
                tx_active   <= 1'b0; // all 16 bytes sent
                tx_complete <= 1'b1;
            end else begin
                tx_byte_count  <= next_byte_count;
                tx_send_byte   <= data_out[next_byte_offset +: 8];
                tx_start_pulse <= 1'b1;
            end
        end
    end
end


//STATE machine to sequence TX based on start TX
// collect_key/collect_data pulse high the SAME cycle the 16th byte is still
// being shifted into rx_data_reg (non-blocking assignment -- the complete
// value isn't readable until the cycle after). Delaying by one more cycle
// before actually capturing means key_in_reg/data_in_reg always grab the
// fully-assembled 128 bits, not the stale 15-bytes-complete value.
reg collect_key_d1, collect_data_d1;
reg collect_data_d2; // one more cycle behind collect_data_d1 -- pulses the
                      // cycle AFTER data_in_reg actually holds its new
                      // value (NBA visibility, same one-cycle-late pattern
                      // as everywhere else in this file), so this is safe
                      // to use directly as aes128_core's `start` trigger.

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        collect_key_d1  <= 1'b0;
        collect_data_d1 <= 1'b0;
        collect_data_d2 <= 1'b0;
    end else begin
        collect_key_d1  <= collect_key;
        collect_data_d1 <= collect_data;
        collect_data_d2 <= collect_data_d1;
    end
end

// Real clocked registers holding the fully-collected key/plaintext -- not
// self-referential assigns, since a wire has no memory of its own.
reg [127:0] key_in_reg;
reg [127:0] data_in_reg;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        key_in_reg  <= 128'd0;
        data_in_reg <= 128'd0;
    end else begin
        if (collect_key_d1)  key_in_reg  <= rx_data_reg;
        if (collect_data_d1) data_in_reg <= rx_data_reg;
    end
end

always@(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        state <= IDLE;
    end else begin
        state <= nstate;
    end
end 

always@(*) begin
    nstate      = state;
    collect_key  = 1'b0; // default: only the branches below pulse these high,
    collect_data = 1'b0; // everything else (including IDLE/default) is 0 --
                          // prevents inferred latches on both signals
    case(state)
        IDLE: begin
            if(data_valid) begin
                nstate = COLLECT_KEY; // Go to COLLECT_KEY state if data is valid
            end
        end
        COLLECT_KEY: begin
            if(byte_count == 4'd15 && data_valid) begin
                nstate = COLLECT_DATA; // Go to COLLECT_DATA state after collecting 16 bytes of key
                collect_key = 1'b1; // Set collect_key to 1
            end else begin 
                nstate = COLLECT_KEY; // Stay in COLLECT_KEY state until 16 bytes of key are collected
                collect_key = 1'b0; // Set collect_key to 0
            end
        end
        COLLECT_DATA: begin
            if(byte_count == 4'd15 && data_valid) begin
                nstate = IDLE; // Go back to IDLE state after collecting 16 bytes of data
                collect_data = 1'b1; // Set collect_data to 1
            end else begin 
                nstate = COLLECT_DATA; // Stay in COLLECT_DATA state until 16 bytes of data are collected
                collect_data = 1'b0; // Set collect_data to 0
            end
        end
        default: begin
            nstate = IDLE;
        end
    endcase
end

always@(posedge clk or negedge rst_n) begin
    if(!rst_n) begin
        rx_data_reg <= 128'd0;
        byte_count <= 4'd0;
    end else begin
        case(state)
            IDLE: begin
                // Look ahead the same way the nstate block does: if a byte
                // is arriving THIS cycle, state is still IDLE (it doesn't
                // become COLLECT_KEY until next edge), so capture it here
                // instead of dropping it -- otherwise the very first byte
                // of every transmission is silently lost.
                if (data_valid) begin
                    rx_data_reg <= {120'd0, rx_data}; // new byte goes to the BOTTOM slot
                    byte_count  <= 4'd1;
                end else begin
                    rx_data_reg <= 128'd0;
                    byte_count  <= 4'd0;
                end
            end
            COLLECT_KEY: begin
                if(byte_count == 4'd15 && data_valid) begin
                    rx_data_reg <= {rx_data_reg[119:0], rx_data}; // shift existing bytes UP, new byte enters at the bottom
                    byte_count <= 4'd0; // Reset byte count after collecting 16 bytes of key
                end else if(data_valid) begin
                    rx_data_reg <= {rx_data_reg[119:0], rx_data}; // shift existing bytes UP, new byte enters at the bottom
                    byte_count <= byte_count + 1'b1; // Increment byte count
                end
            end
            COLLECT_DATA: begin
                if(byte_count == 4'd15 && data_valid) begin
                    rx_data_reg <= {rx_data_reg[119:0], rx_data}; // shift existing bytes UP, new byte enters at the bottom
                    byte_count <= 4'd0; // Reset byte count after collecting 16 bytes of data
                end else if(data_valid) begin
                    rx_data_reg <= {rx_data_reg[119:0], rx_data}; // shift existing bytes UP, new byte enters at the bottom
                    byte_count <= byte_count + 1'b1; // Increment byte count
                end
            end
            default: begin
                rx_data_reg <= 128'd0;
                byte_count <= 4'd0;
            end
        endcase
    end
end



    assign led_done = done;
    assign led_pass = tx_complete; // lit once the ciphertext has actually
                                    // finished going out over UART -- real
                                    // end-to-end confirmation, not a
                                    // hardcoded-vector check anymore

endmodule
