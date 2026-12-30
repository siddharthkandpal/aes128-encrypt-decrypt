# Design Considerations

Every non-obvious decision in this project, the alternatives that were rejected, and
why. Ordered roughly by how likely each is to come up if someone asks "why did you do
it that way."

---

## 1. Clock frequency, baud rate, and the divisor

**`CLK_FREQ_HZ` is not a setting - it's a statement of fact.** The Arty A7-35T has a
100 MHz oscillator soldered to pin E3. The parameter tells the UART modules what they're
running on so they can compute the right divisor. Setting it wrong doesn't change the
clock; it just makes the module miscount and transmit at the wrong rate.

**`BAUD_RATE` is a genuine choice**, but a conventional one. 115200 is standard,
universally supported by terminal software, and fast enough not to be tedious. The only
hard requirement is that both ends agree - it appears in `uart_tx`, `uart_rx`, and
`huart2.Init.BaudRate` on the STM32.

**The divisor is how a real clock becomes a bit rate:**

```
uart_tx:  DIVISOR       = CLK_FREQ_HZ / BAUD_RATE          = 100e6 / 115200      = 868
uart_rx:  TICKS_PER_BIT = CLK_FREQ_HZ / (BAUD_RATE * 16)   = 100e6 / 1,843,200   = 54
```

One bit is held for 868 clocks (8.68 µs). A full byte frame - start + 8 data + stop - is
8,680 clocks. Sending the 32-byte payload takes ~278,000 clocks, while the AES
encryption itself finishes in ~12. **The link is four orders of magnitude slower than
the core it feeds**, which is why core latency is irrelevant at the system level and why
pipelining the key schedule was about closing timing, not throughput.

### Truncation error, and why it nearly bit us

Integer division throws away the fraction, and on the RX side that error is amplified
because the `÷16` happens *before* the truncation:

| Clock | TX divisor | TX error | RX ticks/bit | RX bit = 16×ticks | ideal | RX error |
|---|---|---|---|---|---|---|
| 100 MHz | 868 | +0.006% | 54 | 864 | 868.06 | **-0.47%** |
| 25 MHz | 217 | +0.006% | 13 | 208 | 217.01 | **-4.15%** |

UART resynchronises on every start bit, so drift only accumulates over ~9.5 bit times
before being zeroed. At 25 MHz that put the sampling point ~39% of a bit off by the stop
bit - inside the 50% margin, but only barely. The 100 MHz configuration is nearly nine
times more accurate.

**Consequence worth knowing:** the build that worked on hardware (25 MHz) had
*significantly worse* UART timing than the build that later produced corruption
(100 MHz). That rules out baud accuracy as the cause of that bug.

**Porting rule:** change `CLK_FREQ_HZ` to match the new board, then check that
`CLK_FREQ_HZ / (BAUD_RATE × 16)` doesn't truncate badly. If it does, pick a different
baud rate or use a PLL to land on a friendlier frequency. That's a legitimate reason to
keep a clocking wizard in a design - not to slow logic down, but to divide cleanly.

---

## 2. Pipelined key schedule vs. one-shot combinational

**Original design:** all 44 words computed in one combinational blob, 10 parallel
`g`/`rcon_rom` instances. `round_key` was valid instantly.

**What happened:** WNS = **-15.645 ns** on real hardware, 805 failing endpoints. The
critical path ran ~40 logic levels deep through the key schedule - Logic Delay 8.220 ns,
Net Delay 17.274 ns, total 25.494 ns against a 10 ns requirement.

**Rejected stopgap:** a `clk_wiz_0` MMCM dividing to 25 MHz. This worked and produced
the first correct hardware result, but it penalised *every* cycle of the entire design to
fix one path.

**Chosen fix:** restructure to one round key per clock - a single reusable `g`/`rcon_rom`
pair indexed by an internal counter, with `curr_w0..w3` fed back each cycle. Combinational
depth per edge collapses to one word's worth of logic.

**The trade:** ~11 extra cycles of latency per key load, in exchange for closing timing
at 4× the clock. Since the UART dominates total time by four orders of magnitude, the
added latency is invisible at the system level.

**Consequence:** `round_key` is no longer valid immediately, which is why `key_ready`
and the `WAIT_KEY` state exist. Without them, `INIT_ROUND` would XOR against a
half-computed key array.

---

## 3. Equivalent inverse cipher vs. straight inverse cipher

Full derivation in `decrypt_design.md`. Summary:

**Straight inverse** is the literal algebraic inverse - round body
`⊕K → IMC → ISR → ISB`, round keys used raw, only one `inv_mix_columns` needed. Rejected
because `AddRoundKey` sits at the *front* of the decrypt round while encryption has it at
the *back*, so the XOR stage physically moves depending on direction.

**Equivalent inverse** (chosen) exploits `IMC(S ⊕ K) = IMC(S) ⊕ IMC(K)` to swap the XOR
past the mixing stage, giving round body `ISB → ISR → IMC → ⊕K'` - structurally identical
to encrypt's `SB → SR → MC → ⊕K`.

**The cost:** round keys 1-9 must be pre-transformed through `InvMixColumns`, requiring a
**second** `inv_mix_columns` instance (state path and key path both need one in the same
cycle, and the module is combinational so one instance can't serve both).

**Why K₀ and K₁₀ stay raw:** they sit outside the round loop, in `INIT_ROUND` and
`FINAL_ROUND`, neither of which does column mixing. No mixing means no swap means no
compensation. That's what `round_index != 0 && round_index != 10` encodes.

---

## 4. Parallel forward/inverse chains vs. mid-chain muxing

Both transform chains run **continuously, every cycle, in both directions**:

```
state_reg ──┬── sbox×16     → shift_rows     → mix_columns
            └── inv_sbox×16 → inv_shift_rows → inv_mix_columns
```

Nothing selects between them until a single mux on `round_key_xor_in`.

**Why:** `sbox` and `inv_sbox` both read `state_reg` directly - neither feeds the other -
so the chains are genuinely independent and no mid-chain muxing is needed.

**The trade:** wasted switching power on the unused chain, in exchange for far simpler
wiring and one mux point instead of three. On an FPGA with spare fabric this is the right
call. On a power-constrained ASIC you'd reconsider, likely with clock/operand gating.

---

## 5. CDC: the two-flop synchroniser on `rx_line`

`rx_line` arrives from the STM32, which runs on a completely independent oscillator, so
it can transition arbitrarily close to an FPGA clock edge. Sampling it directly risks
metastability - a flip-flop caught between states, resolving unpredictably.

`uart_rx.v` passes it through `rx_sync_0 → rx_sync_1` and **every** downstream read uses
`rx_sync_1`, never the raw pin.

**Worth knowing:** simulation cannot catch the absence of this. `iverilog` samples
cleanly and instantaneously; it has no model of metastability. The synchroniser is pure
insurance against a failure mode only real silicon exhibits.

---

## 6. State byte ordering

Byte 0 is the MSB (`state_in[127:120]`), byte 15 the LSB (`state_in[7:0]`), and the 4×4
state matrix fills **column-major** - `b0,b1,b2,b3` form column 0 reading downward.

This convention is set in `shift_rows.v` and followed identically in
`inv_shift_rows.v`, `mix_columns.v`, `inv_mix_columns.v`, and the SubBytes wiring in
`aes128_core.v`. It also matches the wire protocol: the STM32 sends MSB-first, and the RX
collector shifts each new byte into the bottom of `rx_data_reg`.

Getting this wrong produces valid-looking but incorrect ciphertext rather than an obvious
failure - one of the harder bug classes in this project, and the reason a
distinct-byte test vector (`000102...0f`) is used everywhere instead of all-zeros.

---

## 7. One shared round datapath vs. unrolled rounds

One set of transform instances is reused across all 11 rounds, with `state_reg` as the
feedback register, rather than instantiating 10 copies of the round logic.

**Trade:** 11 cycles per block instead of 1, for roughly a tenth of the area. Given the
UART bottleneck, throughput was never the constraint. A fully unrolled pipelined variant
would be the right answer for a high-throughput core, and is the natural extension if
this project is ever revisited for performance.

---

## 8. Declare-before-use ordering

All `wire`/`reg`/`localparam` declarations appear before first use, in every module.

**Why it matters:** Vivado's elaboration auto-creates an **implicit 1-bit net** the first
time it encounters an undeclared identifier. A 128-bit signal referenced before its real
declaration gets silently truncated to 1 bit *in the synthesised netlist*, while
`iverilog` - which elaborates the whole module before running - resolves it correctly and
simulates clean.

This produced Vivado warnings `Synth 8-6901` and `Synth 8-8895` and affected `state_reg`,
`state`, and `rx_data`. It is the sharpest sim-vs-synthesis divergence encountered in the
project: **simulation cannot catch it, by construction.**

---

## 9. Testbench parameter scaling

`tb_uart_tx.v` uses 1 MHz / 100k and `tb_uart_rx.v` uses 1.6 MHz / 100k, purely so
simulations don't take 868 cycles per bit.

**Caveat:** both scaled configurations divide *evenly* (`DIVISOR = 10`,
`TICKS_PER_BIT = 1`), so the unit benches never exercise the truncation case. That gap is
covered by `tb_aes128_top.v`, which runs at the real 100 MHz / 115200 values.

**What no testbench covers:** `tb_aes128_top.v` drives both the reference sender and
receiver from the *same* `clk` as the DUT. Both ends therefore share a bit period exactly
and their divisor errors cancel. The bench is **structurally incapable** of detecting a
baud mismatch - there's no second oscillator to mismatch against. Nor does it model
signal integrity, metastability, STM32 firmware, or power-up ordering between the boards.

---

## 10. Protocol: fixed-order, unframed

The STM32 sends 32 bytes - 16 key then 16 plaintext, MSB-first - with no framing bytes,
no length field, and no checksum. Arrival of the 32nd byte *is* the trigger
(`collect_data_d2` drives `start` directly).

**Trade:** minimal RX logic and no protocol state to get wrong, at the cost of no
resynchronisation. A single dropped or spurious byte permanently misaligns the collector,
and every subsequent block is wrong with no way to detect it.

**Known limitation:** `aes128_core`'s `decrypt` input is hardwired to `1'b0` at the top
level. Exposing decryption over UART needs a direction bit in the protocol - the natural
extension is a mode byte ahead of the payload, which would also give a natural
resynchronisation point.

---

## 11. `key_ready` as a level, not a pulse

`key_expansion` sets `key_ready` high in `DONE` and holds it (nothing in `IDLE` clears
it), rather than emitting a one-cycle pulse.

**Why:** a consumer can `wait()` on it or sample it whenever, without having to catch a
single cycle. `WAIT_KEY` polls it every cycle. A pulse would have required the core to
latch it, adding state for no benefit.

It's cleared in `LOAD`, so a new expansion correctly deasserts it before the next
`key_ready` rises.

---

## 12. `decrypt` is read live, not latched (deferred)

`aes128_core` latches two of its three data inputs at `LOAD` - `data_in` into
`state_reg`, `key_in` via `key_expansion`'s `load` pulse. `decrypt` is the exception:
it's read combinationally in seven places and must stay stable for the entire ~12-cycle
operation.

**Deliberately left as-is.** It isn't a bug in the current system: `aes128_top` captures
the direction into `mode_reg` once, 32 bytes before `start` fires, and doesn't touch it
again until the next transaction. So `decrypt` is already stable throughout.

**The objection is contract consistency, not correctness.** Nothing in the port list
says two inputs are sampled once while the third must be held for the whole operation,
and a future user would reasonably assume all three behave alike.

**Revisit before the AXI4-Lite wrapper.** There, `decrypt` would come from a control
register bit that software can write at any time - including mid-operation, which would
silently produce a half-encrypted, half-decrypted block with no error indication. The
fix is one flip-flop: capture `decrypt` into `decrypt_r` at `LOAD` and use `decrypt_r`
downstream.

## 13. Dead code

**`gf_mult.v` is an unimplemented stub** and nothing instantiates it. `mix_columns.v`
inlines `xtime` as a conditional shift/XOR (encryption needs only constants 1, 2, 3, and
`3 = xtime(a) ^ a`); `inv_mix_columns.v` uses `mul2`/`mul4`/`mul8` functions composed per
the binary decomposition of 9, 11, 13, 14. The generic multiplier was never needed.

**Action: `git rm rtl/gf_mult.v`.**
