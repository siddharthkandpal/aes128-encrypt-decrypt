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

    output wire led_done,  // LD4 -- lit once the FSM reaches DONE
    output wire led_pass   // LD5 -- lit only if data_out matches expected
);

    // ------------------------------------------------------------------
    // Hardcoded known-answer test vector (FIPS-197 Appendix B), same one
    // used in sim/tb_aes128_core.v.
    // ------------------------------------------------------------------
    localparam [127:0] TEST_KEY        = 128'h000102030405060708090a0b0c0d0e0f;
    localparam [127:0] TEST_PLAINTEXT  = 128'h00112233445566778899aabbccddeeff;
    localparam [127:0] EXPECTED_CIPHER = 128'h69c4e0d86a7b0430d8cdb78070b4c55a;

    // TODO: BTN0 is a raw mechanical button -- it'll bounce (glitch
    // rapidly) for a few milliseconds when pressed, and it stays high for
    // the entire time it's held down (not a clean one-cycle pulse like
    // `start` gets in the testbench). Feeding it straight into
    // aes128_core's `start` input as-is may cause multiple LOAD/restart
    // cycles from one press. Think about whether you need a debouncer
    // and/or edge-detector here before wiring it to `start` below.
    wire start;
    assign start = btn_start; // placeholder -- revisit per the TODO above

    wire [127:0] data_out;
    wire         done;

    aes128_core core_inst (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .decrypt  (1'b0),           // encrypt only -- decrypt was descoped
        .key_in   (TEST_KEY),
        .data_in  (TEST_PLAINTEXT),
        .data_out (data_out),
        .done     (done)
    );

    assign led_done = done;
    assign led_pass = done && (data_out == EXPECTED_CIPHER);

endmodule
