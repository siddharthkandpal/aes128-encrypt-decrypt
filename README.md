# AES-128 Encryption — RTL from Scratch

A from-scratch Verilog implementation of AES-128 **encryption**, built to
understand every transformation in the algorithm rather than to drop in a
black-box IP core. Every module below was hand-designed and hand-debugged,
verified first against an independent Python/OpenSSL golden reference, then
against real Icarus Verilog simulation. Target hardware is a Digilent
Arty A7 (Xilinx Artix-7); board bring-up is the current next step.

**Status: encryption datapath complete and verified end-to-end.** Decryption
was explicitly descoped — see [Scope](#scope) below.

## Verification result

`sim/tb_aes128_core.v` drives three independently-verified AES-128-ECB
known-answer vectors through the full core and checks the ciphertext:

| Source | Key | Plaintext | Ciphertext |
|---|---|---|---|
| FIPS-197 Appendix B | `000102030405060708090a0b0c0d0e0f` | `00112233445566778899aabbccddeeff` | `69c4e0d86a7b0430d8cdb78070b4c55a` |
| NIST SP 800-38A F.1.1 | `2b7e151628aed2a6abf7158809cf4f3c` | `6bc1bee22e409f96e93d7e117393172a` | `3ad77bb40d7a3660a89ecaf32466ef97` |
| All-zero key/plaintext | `00000000000000000000000000000000` | `00000000000000000000000000000000` | `66e94bd4ef8a2c3b884cfa59ca342b2e` |

All three pass, including a back-to-back second and third run through the
FSM's `DONE -> IDLE -> LOAD` restart path — not just a single one-shot run.

## How the pieces fit together

AES-128 encryption is: one initial `AddRoundKey`, nine full rounds of
`SubBytes -> ShiftRows -> MixColumns -> AddRoundKey`, then one final round
of `SubBytes -> ShiftRows -> AddRoundKey` (MixColumns is skipped in the
final round). In parallel, the single 128-bit cipher key is expanded once,
up front, into 11 round keys (one for the initial step and one per round).

This repo splits that into small, independently testable modules, then ties
them together in one top-level FSM + datapath module.

### `rtl/sbox.v` — SubBytes lookup

A 256-entry ROM implementing the AES S-box: a fixed byte-substitution table
(derived from multiplicative inverse in GF(2^8) composed with an affine
transform, but implemented here as a direct lookup table rather than
computed live). Used both by `SubBytes` in the main datapath and by the key
schedule's `SubWord` step. Verified against the standard published S-box
table (FIPS-197 Figure 7).

### `rtl/shift_rows.v` — ShiftRows

Purely combinational byte rewiring — no arithmetic. Treats the 128-bit
state as a 4x4 matrix of bytes (column-major) and cyclically left-shifts
row *r* by *r* positions: row 0 unchanged, row 1 shifted by 1, row 2 by 2,
row 3 by 3. Verified against the FIPS-197 worked example.

### `rtl/mix_columns.v` — MixColumns

Treats each of the 4 columns of the state as a 4-term polynomial over
GF(2^8) and multiplies it by the fixed matrix

```
[2 3 1 1]
[1 2 3 1]
[1 1 2 3]
[3 1 1 2]
```

Multiplication by 2 (`xtime`) is a left shift with a conditional XOR by
`0x1B` (the reduction polynomial `x^8+x^4+x^3+x+1`, reduced mod 2) whenever
the shift overflows past bit 7. Multiplication by 3 is `xtime(a) XOR a`.
Verified against the FIPS-197 worked example's post-ShiftRows state.

### `rtl/add_round_key.v` — AddRoundKey

The simplest module: `state_out = state_in ^ round_key`. Self-inverse (XOR
undoes itself), reused as-is 11 times per encryption — once for the initial
step and once per round — with the FSM changing what feeds its two inputs
each cycle rather than instantiating it 11 times.

### `rtl/rcon_rom.v` — Round constants

A small lookup table producing `Rcon[i]` for `i = 1..10`, needed by the key
schedule. Each `Rcon[i]` is a word with only its top byte nonzero, equal to
`x^(i-1)` in GF(2^8): `01, 02, 04, 08, 10, 20, 40, 80, 1B, 36`.

### `rtl/g.v` — Key schedule's per-round-key helper function

Implements the `g()` transformation from FIPS-197 Section 5.2: `RotWord`
(1-byte left rotate of a 32-bit word), then `SubWord` (each of the 4 bytes
through `sbox.v`), then XOR the round constant into only the top byte. Has
to be its own module rather than a Verilog `function` because `sbox.v` is a
module and Verilog functions can't instantiate other modules.

### `rtl/key_expansion.v` — AES-128 key schedule

Expands the 128-bit cipher key into all 11 round keys (44 32-bit words)
combinationally, following the FIPS-197 recurrence
(`w[i] = w[i-4] ^ w[i-1]`, or `w[i] = w[i-4] ^ g(w[i-1])` when `i mod 4 == 0`),
using 10 instances each of `rcon_rom` and `g`. All 44 words are computed
continuously; on the `load` pulse they're latched into an 11-entry register
array. `round_key` is then a pure combinational read from that array,
selected by `round_index` — no recomputation needed after the initial load.
Verified word-for-word against the published FIPS-197 Appendix A.1 key
schedule for the test key.

### `rtl/aes128_core.v` — Round FSM + datapath

Ties everything above together. Uses one instance each of `add_round_key`,
`sbox` (x16), `shift_rows`, `mix_columns`, and `key_expansion` — reused
across all 11 rounds by cycling a single working register (`state_reg`)
through the pipeline once per clock, rather than unrolling 11 copies of the
datapath in space.

States: `IDLE -> LOAD -> INIT_ROUND -> ROUNDS (round_index 1..9) ->
FINAL_ROUND -> DONE -> IDLE`.

- **IDLE**: waits for `start`; pulses `load` for one cycle into
  `key_expansion` on the transition out.
- **LOAD**: latches `data_in` into `state_reg`.
- **INIT_ROUND**: `state_reg ^ round_key[0]` — the one XOR-only step with no
  SubBytes/ShiftRows/MixColumns.
- **ROUNDS**: each cycle runs the full
  `SubBytes -> ShiftRows -> MixColumns -> AddRoundKey(round_key[round_index])`
  chain and writes the result back into `state_reg` for the next cycle.
- **FINAL_ROUND**: same chain minus MixColumns, using `round_key[10]`.
- **DONE**: `state_reg` holds the finished ciphertext; `data_out` and `done`
  are driven from here.

A combinational mux selects what feeds `add_round_key`'s data input each
cycle (`state_reg` for `INIT_ROUND`, the MixColumns output for `ROUNDS`, the
ShiftRows output for `FINAL_ROUND`), and `state_reg <= ark_result` in every
round-processing state is what makes the loop advance — each round's
completed output becomes the next round's starting point.

## Scope

**Decryption is intentionally not implemented.** `inv_sbox.v`,
`inv_shift_rows.v`, `inv_mix_columns.v`, and `gf_mult.v` exist as skeleton
files but were deliberately descoped to focus on getting one direction
fully correct and deeply understood first. `aes128_top.v` (the Arty A7
board wrapper — clocking, I/O interface, pin constraints) is also still a
skeleton; hardware bring-up is the next phase of this project.

## Layout

```
docs/
  architecture.md      Design doc: block diagram, FSM sketch, resource budget
rtl/
  sbox.v               SubBytes lookup table (256-entry ROM)
  shift_rows.v         ShiftRows
  mix_columns.v        MixColumns
  add_round_key.v      AddRoundKey
  rcon_rom.v           Round constants for the key schedule
  g.v                  Key schedule per-round helper (RotWord+SubWord+Rcon)
  key_expansion.v      AES-128 key schedule (11 round keys)
  aes128_core.v        Round FSM + datapath (encrypt)
  aes128_top.v         Arty A7 board wrapper (skeleton, not yet built)
  inv_sbox.v           Inverse S-box (skeleton, decrypt descoped)
  inv_shift_rows.v     Inverse ShiftRows (skeleton, decrypt descoped)
  inv_mix_columns.v    Inverse MixColumns (skeleton, decrypt descoped)
  gf_mult.v            GF(2^8) multiplier (skeleton, decrypt descoped)
sim/
  tb_aes128_core.v     End-to-end testbench, 3 known-answer vectors
  tb_key_expansion.v   Key schedule testbench (all 11 round keys)
  tb_add_round_key.v   Unit testbench
  tb_shift_rows.v      Unit testbench
  tb_mix_columns.v     Unit testbench
python_model/
  generate_vectors.py  Golden-reference vector generator (cryptography pkg)
  vectors.mem          Generated test vectors
```

## Running the tests

```
cd AES128-Encryption
iverilog -o tb_aes128_core.vvp rtl/aes128_core.v rtl/add_round_key.v \
  rtl/key_expansion.v rtl/g.v rtl/rcon_rom.v rtl/sbox.v rtl/shift_rows.v \
  rtl/mix_columns.v sim/tb_aes128_core.v
vvp tb_aes128_core.vvp
```

Individual module testbenches in `sim/` follow the same
`iverilog <rtl files> <testbench> && vvp <output>` pattern.

## What the core does

`aes128_core` takes a 128-bit plaintext block and a 128-bit AES-128 cipher
key, and on a single-cycle `start` pulse, produces the correct 128-bit
AES-128 ciphertext block a fixed number of cycles later (asserting `done`),
by expanding the key into 11 round keys once and then cycling one shared
SubBytes/ShiftRows/MixColumns/AddRoundKey datapath through 11 rounds against
a self-updating state register — reproducing, cycle-accurately, the exact
transformation defined in FIPS PUB 197.

## Reference

FIPS PUB 197 (the AES specification) is the primary reference throughout —
every module's header comment cites the relevant section. NIST SP 800-38A
supplied one of the additional verification vectors.
