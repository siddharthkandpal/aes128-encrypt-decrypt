// aes128_top.v
// Arty A7 board wrapper around aes128_core.v.
//
// Real interface: STM32 sends a 32-byte payload (16-byte key + 16-byte
// plaintext, MSB-first, no framing) over UART. The RX collector below
// assembles both, auto-triggers aes128_core once complete, and the TX
// sequencer streams the 16-byte ciphertext back out. LD4 lights once the
// FSM reaches DONE, LD5 lights once the ciphertext has actually finished
// going out over UART -- a real end-to-end confirmation, not just "it ran."
//
// Board pin mapping goes in a separate .xdc constraints file, not here.
//
// Pins (from Arty A7 reference manual / master XDC):
//   clk       -> E3 = 100 MHz onboard oscillator, constrained at its real
//                10ns period. All internal logic runs directly on this --
//                key_expansion.v is now pipelined (see bring_up_journal.md,
//                Phase 8) so the 25MHz clk_wiz_0 workaround is no longer
//                needed.
//   rst_n     -> CK_RST = C2 (idles high, low when pressed -- matches
//                active-low rst_n directly, no inversion needed)
//   led_done  -> LD4    = H5
//   led_pass  -> LD5    = J5

module aes128_top (
    input  wire clk,       // Arty A7 100 MHz onboard oscillator (E3),
                            // drives all internal logic directly
    input  wire rst_n,     // CK_RST, active-low
    input  wire uart_rx,    // Pmod JD pin 2, idles high, low during start bit, etc.
    input  wire mode,


    output wire uart_tx,   // Pmod JD pin 1, idles high, low during start bit, etc.
    output wire led_done,  // LD4 -- lit once the FSM reaches DONE
    output wire led_pass   // LD5 -- lit only if data_out matches expected
);

localparam [1:0] IDLE = 2'b0;
localparam [1:0] COLLECT_KEY = 2'b01; // collect 16 bytes of data from UART RX before starting AES core
localparam [1:0] COLLECT_DATA = 2'b10; // collect 16 bytes of data from UART RX before starting AES core

// ------------------------------------------------------------------
// All signal declarations up front, before any instantiation/assign/
// always block references them. Vivado synthesis (unlike iverilog,
// which does a full elaboration pass first) auto-creates an implicit
// 1-bit wire the first time it sees an undeclared identifier used as a
// net -- so a multi-bit signal referenced before its real declaration
// gets silently truncated to 1 bit in the real netlist while simulating
// completely fine. See Vivado warnings Synth 8-8895 / bring_up_journal.md.
// ------------------------------------------------------------------
wire         start;
wire         busy_tx;
wire [127:0] data_out;
wire         done;

reg  [127:0] rx_data_reg; // reg to take in incoming data from UART RX
wire [7:0]   rx_data;
reg  [1:0]   state, nstate;
wire         data_valid;
reg          collect_data;
reg          collect_key;
reg  [3:0]   byte_count; // count the number of bytes received from UART RX

reg          done_d1;
wire         done_rise;
reg          busy_tx_d1;
wire         busy_tx_fall;

reg  [3:0]   tx_byte_count;
reg          tx_active;
reg          tx_start_pulse;
reg  [7:0]   tx_send_byte;
reg          tx_complete;

wire [3:0]   next_byte_count;
wire [6:0]   next_byte_offset;

reg          collect_key_d1, collect_data_d1;
reg          collect_data_d2;

reg  [127:0] key_in_reg;
reg  [127:0] data_in_reg;

// FSM to take in the incoming data from the UART RX and send it to the AES core. The FSM will also take the output from the AES core and send it to the UART TX.

    // start fires automatically once the RX collector finishes assembling
    // both key_in_reg and data_in_reg -- see collect_data_d2 below, timed
    // to pulse exactly the cycle data_in_reg holds its freshly-loaded value.
    assign start = collect_data_d2;
    // busy_tx driven by uart_tx_inst below, used by the TX sequencer
    // to know when each byte has finished sending

    aes128_core core_inst (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .decrypt  (mode),   // encrypt only -- decrypt was descoped // added mode to chose the pinmode. // assign to some SW.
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
        .data_out   (rx_data),
        .data_valid (data_valid)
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


// ------------------------------------------------------------------
// TX-side sequencer: watches `done` from aes128_core and feeds
// uart_tx_inst one byte at a time (MSB-first, matching the link's byte
// order), waiting for `busy_tx` to fall (byte fully sent) before loading
// and pulsing `start` for the next one. Uses its own tx_byte_count --
// deliberately NOT the RX collector's byte_count, since these run at
// different times but could in principle overlap.
// ------------------------------------------------------------------
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) done_d1 <= 1'b0;
    else         done_d1 <= done;
end
assign done_rise = done && !done_d1; // done is a level signal -- only act on its rising edge

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) busy_tx_d1 <= 1'b0;
    else         busy_tx_d1 <= busy_tx;
end
assign busy_tx_fall = !busy_tx && busy_tx_d1; // marks "that byte just finished going out"

// Byte index -> bit offset into data_out, MSB-first (byte 0 = bits
// [127:120], byte 15 = bits [7:0]). Precomputed here instead of inline so
// the always block below just reads "the next byte", not a pile of algebra.
assign next_byte_count = tx_byte_count + 4'd1;
assign next_byte_offset = (4'd15 - next_byte_count) * 8;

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
// collect_data_d2 is one more cycle behind collect_data_d1 -- pulses the
// cycle AFTER data_in_reg actually holds its new value (NBA visibility,
// same one-cycle-late pattern as everywhere else in this file), so this is
// safe to use directly as aes128_core's `start` trigger.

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
