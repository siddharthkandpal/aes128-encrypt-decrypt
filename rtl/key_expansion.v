// key_expansion.v
// AES-128 key schedule: expands the 128-bit cipher key into 11 round keys
// (round keys 0..10, 128 bits each = 44 32-bit words total).
//
// Per-word recurrence (FIPS-197 Section 5.2):
//   w[i] = w[i-4] XOR w[i-1]                         if i mod 4 != 0
//   w[i] = w[i-4] XOR (SubWord(RotWord(w[i-1])) ^ Rcon[i/4])   if i mod 4 == 0
// where RotWord is a 1-byte left rotate and SubWord applies sbox.v to each
// byte of the word.
//
// Design decision: expand all 11 round keys combinationally/up-front from
// the 128-bit key (simple, uses more registers/logic, easy to verify), or
// generate one round key per clock in lockstep with the round FSM in
// aes128_core.v (fewer registers, tighter coupling to the FSM — decide
// alongside the FSM design in aes128_core.v).
//
// Reference: FIPS-197, Section 5.2, Figure 11.

module key_expansion (
    input  wire        clk,
    input  wire        rst_n,
    input  wire         load,        // latch new cipher key on this pulse
    input  wire [127:0] cipher_key,
    input  wire  [3:0]  round_index, // which round key to output (0..10)
    output wire [127:0] round_key
);

    // TODO: implement key schedule (instantiate sbox.v for SubWord,
    // rcon_rom.v for Rcon[i/4]).

endmodule
