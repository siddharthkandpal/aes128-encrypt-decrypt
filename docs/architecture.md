# AES-128 RTL Architecture

## 1. Top-level block diagram

```
                    +---------------------------------------------------+
                    |                  aes128_top.v                     |
                    |  (Arty A7 wrapper: clk/rst, control regs, LEDs)   |
                    |                                                    |
   plaintext[127:0] |   +--------------------------------------------+  |
   key[127:0]  ----->---|              aes128_core.v                 |  |
   start        --->---|  (datapath + round FSM, enc/dec select)     |  |
                    |   |                                              | |
   ciphertext<------|<--|  +----------------+   +------------------+  | |
   done        <----|<--|  | key_expansion  |   |  round datapath  |  | |
                    |   |  +----------------+   |  SubBytes        |  | |
                    |   |                        |  ShiftRows       |  | |
                    |   |                        |  MixColumns      |  | |
                    |   |                        |  AddRoundKey     |  | |
                    |   |                        +------------------+  | |
                    |   +--------------------------------------------+  |
                    +---------------------------------------------------+
```

`aes128_core.v` is one datapath shared by encryption and decryption (mode select
bit chooses forward vs. inverse SubBytes/ShiftRows/MixColumns and reverses the
round-key order). Whether you actually share the datapath or build two
separate ones is one of the first design decisions below.

## 2. Data widths & round structure

- State: 128 bits, viewed as a 4x4 byte matrix (column-major, per FIPS-197).
- Key: 128 bits -> key schedule expands to 11 round keys (176 bytes / Nr+1
  round keys, Nr = 10 for AES-128).
- Round count: 1 initial AddRoundKey + 9 full rounds + 1 final round (no
  MixColumns in the final round).

## 3. Module breakdown

| Module | Purpose | Notes / design choice |
|---|---|---|
| `sbox.v` | Byte substitution, forward | LUT-ROM (256x8, fast, more BRAM) vs. composite-field GF(2^8) logic (fewer resources, more interesting RTL, more latency). Pick one - composite field is the better resume story. |
| `inv_sbox.v` | Byte substitution, inverse | Same choice as above, mirrored. |
| `shift_rows.v` | Cyclic left-shift rows 0-3 by 0/1/2/3 bytes | Pure wiring/mux, combinational. |
| `inv_shift_rows.v` | Cyclic right-shift, inverse | Pure wiring, combinational. |
| `mix_columns.v` | Column mixing via GF(2^8) multiply by {02},{03} | Needs `gf_mult.v` (xtime-based). |
| `inv_mix_columns.v` | Inverse mixing via multiply by {0e},{0b},{0d},{09} | Heavier GF multiplies - decide if you build a generic `gf_mult(a, const)` or four dedicated multiplier instances. |
| `gf_mult.v` | GF(2^8) multiplication, parameterized or per-constant | Core of the "understand the math" part of this project. |
| `add_round_key.v` | 128-bit XOR of state and round key | Trivial, but keep it a separate module for readability/reuse. |
| `key_expansion.v` | Generates all 11 round keys from the 128-bit key | Needs `sbox.v` (for SubWord) and an Rcon table. Decide: expand all keys up front and store in a register array, or expand one round key per cycle in lockstep with the round FSM (saves registers, adds control complexity). |
| `rcon_rom.v` | Round constants Rcon[1..10] | Small ROM/case statement. |
| `aes128_core.v` | Round FSM + datapath mux (enc/dec, round counter, state register) | This is where the encryption-is-not-literally-reversed nuance lives - see Section 5. |
| `aes128_top.v` | Board-level wrapper: register interface, start/done, key/plaintext load, ciphertext/plaintext readback | Talks to the outside world (UART or switches+LEDs on the Arty A7). |

## 4. FSM sketch (`aes128_core.v`)

States: `IDLE -> LOAD -> INIT_ROUND -> ROUND (x9) -> FINAL_ROUND -> DONE -> IDLE`

- `IDLE`: wait for `start`. Latch plaintext/key on the same cycle `start` is
  asserted.
- `LOAD`: kick off key expansion (or begin the first key-expansion step if
  you're doing it iteratively).
- `INIT_ROUND`: AddRoundKey with round key 0 only (no SubBytes/ShiftRows/MixColumns).
- `ROUND` (9x, encryption): SubBytes -> ShiftRows -> MixColumns -> AddRoundKey(i).
- `FINAL_ROUND`: SubBytes -> ShiftRows -> AddRoundKey(10). No MixColumns.
- `DONE`: assert `done`, present `ciphertext`, hold until next `start`.

**Decision (made): the equivalent inverse cipher.**

The two options were:
1. **Straight inverse cipher** - round keys applied in reverse order (10, 9, ..., 0),
   raw, with `AddRoundKey -> InvMixColumns -> InvShiftRows -> InvSubBytes` per round.
   Needs only one `InvMixColumns` instance, but puts `AddRoundKey` at the *front* of
   the decrypt round while encryption has it at the *back* - so the datapath shape
   differs by direction.
2. **Equivalent inverse cipher** *(chosen)* - uses the linearity of `InvMixColumns`
   over XOR to move `AddRoundKey` back to the end of the round, at the cost of
   applying `InvMixColumns` to round keys 1-9 as well. Round body becomes
   `InvSubBytes -> InvShiftRows -> InvMixColumns -> AddRoundKey`, structurally
   identical to the encrypt round, so both directions share one datapath topology
   with per-stage forward/inverse muxes.

Full derivation, the linearity proof, the reason `inv_mix_columns` is instantiated
twice, and the FSM round-index mapping are in **`docs/decrypt_design.md`**.

## 5. Decryption ≠ "run the FSM backwards"

Worth restating since this was the original assumption: decryption is not
encryption run in reverse order with the same operations. Each transformation
needs its own inverse (`InvSubBytes`, `InvShiftRows`, `InvMixColumns`;
`AddRoundKey` is its own inverse since XOR is self-inverse), and the round
keys are consumed last-to-first. Get this wrong and you'll get a decrypt path
that compiles and simulates but produces garbage - a good thing to catch with
the Python golden model before you trust the RTL.

## 6. Verification plan

- `python_model/`: use a known-correct AES-128 implementation (e.g.
  PyCryptodome) purely as a golden reference - generate plaintext/key/
  ciphertext triples, including the official FIPS-197 Appendix B/C test
  vectors, and dump them as a `.txt`/`.mem` file the Verilog testbench reads.
- `sim/tb_aes128_core.v`: directed tests against the FIPS-197 vectors first
  (single known-answer test), then randomized plaintext/key pairs checked
  against the Python model, encrypt-then-decrypt round-trip checks.
- Once simulation passes, bring it up on the Arty A7: simplest path is a UART
  command interface (send key+plaintext bytes in, read ciphertext bytes out)
  so you can test against the same Python vectors over a serial terminal -
  this also gives you a legitimate "hardware-software co-verification" line
  for your resume.

## 7. Suggested 2-3 week timeline

- **Week 1**: `sbox.v`/`inv_sbox.v` (commit to LUT vs. composite field),
  `gf_mult.v`, `shift_rows.v`/`inv_shift_rows.v`, `mix_columns.v`/
  `inv_mix_columns.v`, `add_round_key.v`, `key_expansion.v`. Unit-test each
  module standalone against hand-computed or Python-generated values.
- **Week 2**: `aes128_core.v` FSM for encryption only, verified end-to-end
  against FIPS-197 test vectors in simulation.
- **Week 3**: add decryption path (per the Section 4 decision), `aes128_top.v`
  wrapper, and Arty A7 bring-up (UART or switch/LED interface), plus a short
  design write-up for your resume/portfolio.

## 8. Clocking

Decision: run the whole core directly off the Arty A7's 100 MHz onboard
oscillator - no MMCM/Clocking Wizard, no divided-down debug clock. A single
AES round (SubBytes -> ShiftRows -> MixColumns -> AddRoundKey) is a shallow
combinational path even with a LUT-based S-box, so it has comfortable timing
slack at 100 MHz (10 ns period) on an Artix-7. Revisit only if post-synthesis
timing reports say otherwise.

## 9. Arty A7 resource budget (for reference)

Even a fully unrolled, non-pipelined AES-128 core is small relative to either
Arty A7 variant (35T: ~5,200 slices / 50 BRAM; 100T: ~15,850 slices / 135
BRAM). Resource usage isn't the constraint here - correctness and
understanding the datapath is.
