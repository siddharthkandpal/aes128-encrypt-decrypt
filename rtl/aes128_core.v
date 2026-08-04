// aes128_core.v
// Round FSM + datapath. Ties together sbox/inv_sbox, shift_rows/
// inv_shift_rows, mix_columns/inv_mix_columns, add_round_key, and
// key_expansion into a full 10-round AES-128 encrypt/decrypt.
//
// See docs/architecture.md Section 4 for the FSM state diagram and Section
// 5 for the encrypt-vs-decrypt nuance (round key order reverses; inverse
// transforms are genuinely different circuits, not the forward ones run
// backwards). Section 4 also calls out the straight-inverse-cipher vs.
// equivalent-inverse-cipher decision for the decrypt path — make that
// decision before writing this module and record it here:
//
//   Chosen decrypt structure: ___________________________
//
// Suggested state encoding (adjust as needed):
//   IDLE -> LOAD -> INIT_ROUND -> ROUND (counter 1..9) -> FINAL_ROUND -> DONE

module aes128_core (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire         decrypt,      // 0 = encrypt, 1 = decrypt
    input  wire [127:0] key_in,
    input  wire [127:0] data_in,      // plaintext (encrypt) or ciphertext (decrypt)
    output wire [127:0] data_out,     // ciphertext (encrypt) or plaintext (decrypt)
    output wire         done
);

    // ------------------------------------------------------------------
    // State register: holds "the state as of right now." Every stage
    // (SubBytes, ShiftRows, MixColumns, AddRoundKey) reads from this and,
    // when it's its turn, writes back into it on the next clock edge.
    // This register is what makes reusing one add_round_key instance
    // across 11 cycles possible -- see the Option A discussion.
    // ------------------------------------------------------------------
    reg  [127:0] state_reg;

    // TODO: round_key must come from key_expansion.v, indexed by your
    // round counter. Placeholder wire until key_expansion is wired in.
    wire [127:0] current_round_key;

    // ------------------------------------------------------------------
    // add_round_key: ONE instance, reused across all 11 uses (Option A).
    // Its inputs are wired to state_reg / current_round_key, which the
    // FSM below changes every cycle -- the module itself never changes.
    // ------------------------------------------------------------------
    wire [127:0] ark_result;

    add_round_key ark_inst (
        .state_in  (state_reg),
        .round_key (current_round_key),
        .state_out (ark_result)
    );

    // TODO: instantiate key_expansion, sbox/inv_sbox, shift_rows/
    // inv_shift_rows, mix_columns/inv_mix_columns the same way -- one
    // instance each, fed by state_reg (or intermediate wires between
    // stages within a cycle), reused across rounds.

    // TODO: implement round-counter FSM (see docs/architecture.md Section 4).
    // This is the part that decides, each clock cycle: which stage(s) run,
    // what state_reg gets updated to next (ark_result vs. some other
    // stage's output), when current_round_key should advance, and when
    // done/data_out should be driven. That control logic is the real
    // design work here -- everything above is just plumbing.

endmodule
