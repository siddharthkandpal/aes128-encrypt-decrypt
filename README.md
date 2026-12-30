# AES-128 Encrypt/Decrypt Core - RTL to Silicon

A from-scratch Verilog implementation of AES-128, built to understand every
transformation in the algorithm rather than drop in a black-box IP core - then
taken all the way onto an FPGA, through timing closure, and debugged on real
hardware.

Every module here was hand-designed and hand-debugged. Verification runs at three
levels: per-module unit benches, known-answer vectors at the core, and a full
system bench driving the complete UART link. Hardware target is a Digilent
Arty A7-35T (Xilinx Artix-7), with an STM32F429 acting as the host over UART.

**Status: encrypt and decrypt both complete and verified. Running on hardware at
100 MHz.**

## Why this wasn't just a simulation exercise

The parts worth reading about are the ones that only show up once RTL meets
silicon:

**A real timing violation, root-caused and fixed.** The first hardware build
failed with **WNS = -15.645 ns** and 805 failing endpoints. Vivado's intra-clock
path report traced it into the key schedule: a ~40-logic-level combinational
chain, 8.220 ns of logic delay plus 17.274 ns of net delay, 25.494 ns total
against a 10 ns budget. The fix was restructuring `key_expansion.v` to produce
one round key per clock instead of all 44 words combinationally - collapsing the
per-edge depth to a single word's worth of logic. Cost: ~11 cycles of added
latency. Benefit: timing closed at the full 100 MHz instead of the 25 MHz
clock-divider workaround that was the alternative.

**A bug class simulation structurally cannot catch.** Vivado implicitly declares
a **1-bit net** for any identifier referenced before its declaration. A 128-bit
signal referenced ahead of its declaration gets silently truncated to one bit in
the synthesised netlist - while Icarus Verilog, which elaborates the whole module
before running, resolves it correctly and simulates perfectly clean. This showed
up as `Synth 8-6901` / `8-8895` and affected `state_reg`, `state`, and `rx_data`.
Found in synthesis warnings, not waveforms. Every module now declares all
signals before first use.

**Bisecting a hardware bug that wouldn't reproduce in simulation.** When real
ciphertext came back corrupted but simulation passed and timing closed, the next
step was isolating *which half* of the link was at fault. A separate top-level
(`loopback_test_top.v`) jumpers the FPGA's own TX pin to its own RX pin, sends a
known byte, and reports match/mismatch on two LEDs - using the identical UART
parameters as the real design, so it genuinely validates the same divisor
arithmetic. It passed, clearing the entire FPGA-side UART path and narrowing the
problem to the STM32 link.

## Verification

| Bench | Scope | Result |
|---|---|---|
| `tb_aes128_core.v` | Core, encrypt, 3 known-answer vectors | 3/3 |
| `tb_aes128_core_decrypt.v` | Core, decrypt - KAT + round-trip + encrypt regression | 9/9 |
| `tb_aes128_top.v` | Full system: UART in → core → UART out, 5 vectors | 5/5 |
| `tb_key_expansion.v` | All 11 round keys, 2 cipher keys incl. reload | 22/22 |
| `tb_inv_mix_columns.v` | Round-trip against `mix_columns`, 5 vectors | 5/5 |
| Unit benches | `shift_rows`, `inv_shift_rows`, `mix_columns`, `add_round_key`, `uart_tx`, `uart_rx` | pass |

Known-answer vectors are drawn from FIPS-197 Appendix B and NIST SP 800-38A
F.1.1, plus an all-zero case.

**Decryption is verified two independent ways per vector**, which matters: a
round-trip alone would pass even if encrypt and decrypt shared an identical bug.
The known-answer check against published ciphertext rules that out; the
round-trip proves the two directions are genuine inverses. Both run alongside an
encrypt regression so decrypt changes can't silently break the forward path.

## Architecture

AES-128 encryption is one initial `AddRoundKey`, nine rounds of
`SubBytes → ShiftRows → MixColumns → AddRoundKey`, then a final round without
MixColumns. The 128-bit cipher key expands once into 11 round keys.

One shared datapath is reused across all 11 rounds, with `state_reg` as the
feedback register, rather than unrolling 11 copies in space - roughly a tenth the
area at 11 cycles per block instead of 1. Throughput was never the constraint:
the UART link is four orders of magnitude slower than the core (one byte is 8,680
clocks; the encryption itself is ~12).

```
IDLE → LOAD → WAIT_KEY → INIT_ROUND → ROUNDS ×9 → FINAL_ROUND → DONE
```

`WAIT_KEY` exists because the key schedule is pipelined - `round_key` is no
longer valid instantly, so the core blocks on `key_ready` rather than XOR-ing
against a half-computed key array.

### Decryption: the equivalent inverse cipher

Decrypt uses the **equivalent inverse cipher** (FIPS-197 §5.3.5) rather than the
straight inverse, so both directions share one datapath topology with per-stage
forward/inverse muxes.

The straight inverse is the literal algebraic reversal, but it puts `AddRoundKey`
at the *front* of the decrypt round while encryption has it at the *back* - so
the XOR stage would physically move depending on direction. The equivalent
inverse exploits linearity, `IMC(S ⊕ K) = IMC(S) ⊕ IMC(K)`, to swap the XOR past
the mixing stage, making the decrypt round `ISB → ISR → IMC → ⊕K'` - structurally
identical to encrypt's `SB → SR → MC → ⊕K`.

The cost is that round keys 1-9 must themselves be transformed through
InvMixColumns, which means **`inv_mix_columns` is instantiated twice** - once on
the state path, once on the key path. Both results are needed in the same cycle
and the module is combinational, so one instance can't serve both. Keys 0 and 10
sit outside the round loop in states that do no column mixing, so they're used
raw - that's what the `round_index != 0 && round_index != 10` guard encodes.

Full derivation in [`docs/decrypt_design.md`](docs/decrypt_design.md).

## Modules

| Module | Role |
|---|---|
| `sbox.v` / `inv_sbox.v` | SubBytes and its inverse, 256-entry ROMs. The only nonlinear step in AES - without it the whole cipher is linear and solvable by linear algebra. |
| `shift_rows.v` / `inv_shift_rows.v` | Cyclic row shifts, pure rewiring. Provides diffusion *across* columns; without it AES degenerates into four independent 32-bit ciphers. Row 2 is self-inverse, so its wiring is identical in both modules. |
| `mix_columns.v` / `inv_mix_columns.v` | GF(2⁸) column mixing. Forward needs only ×1/×2/×3 so `xtime` is inlined; inverse needs ×9/×11/×13/×14, built from chained `xtime` stages per the binary decomposition (14 = 8+4+2, etc.). |
| `add_round_key.v` | `state ^ round_key`. Self-inverse, so one module serves both directions. The only step where the key enters. |
| `key_expansion.v` | **Pipelined** - one round key per clock, single reusable `g`/`rcon_rom` pair indexed by a counter, feeding back through `curr_w0..w3`. Raises `key_ready` when all 11 keys are valid. Direction-agnostic: decrypt reads the same array in reverse. |
| `g.v` | RotWord + SubWord + Rcon. A module rather than a function, since Verilog functions can't instantiate `sbox`. |
| `rcon_rom.v` | Round constants `x^(i-1)` in GF(2⁸): `01,02,04,08,10,20,40,80,1B,36`. |
| `aes128_core.v` | Round FSM and datapath. Both transform chains run in parallel every cycle; a single mux on `round_key_xor_in` selects forward or inverse. |
| `uart_tx.v` / `uart_rx.v` | Byte-level UART. RX is 16× oversampled with a two-flop CDC synchroniser on `rx_line`, since the STM32 runs on an independent oscillator. |
| `aes128_top.v` | Arty A7 board wrapper: RX collector assembles key+plaintext, auto-triggers the core, TX sequencer streams the ciphertext back. |
| `loopback_test_top.v` | Standalone FPGA UART self-test for hardware bisection. |

## Hardware

STM32F429 sends 32 bytes over UART at 115200 baud - 16-byte key then 16-byte
plaintext, MSB-first, unframed. Arrival of the 32nd byte is itself the start
trigger. The Arty A7 encrypts and streams 16 ciphertext bytes back.

```
STM32 PA2 (USART2_TX) ──→ Pmod JD pin 2  (uart_rx)
STM32 PA3 (USART2_RX) ←── Pmod JD pin 1  (uart_tx)
GND ──────────────────────  GND
```

Clocking runs directly off the Arty's 100 MHz oscillator (pin E3). The UART
divisor is derived at elaboration: `DIVISOR = CLK_FREQ_HZ / BAUD_RATE = 868` for
TX, and `TICKS_PER_BIT = CLK_FREQ_HZ / (BAUD_RATE × 16) = 54` for the oversampled
RX.

## Known open items

- **Hardware corruption bug.** The STM32 receives a repeating byte pattern rather
  than correct ciphertext. Simulation passes, timing closes, and the FPGA
  loopback test passes - so the fault is isolated to the STM32 link or its
  firmware, not the FPGA-side UART or the core. Not yet root-caused.
- **Decryption isn't exposed at the top level.** `aes128_core`'s `decrypt` input
  is tied low in `aes128_top.v`; the UART protocol has no direction bit. The core
  does both and is verified both ways, but the system demo path is encrypt-only.
- **Timing hasn't been re-verified since the decrypt path was added.** The
  100 MHz closure was measured on the encrypt-only datapath, and
  `inv_mix_columns` is roughly twice the logic depth of `mix_columns`.
- **No post-synthesis PPA numbers** - FPGA utilisation only, no gate-level area
  or power.

## Layout

```
docs/
  architecture.md            Block diagram, FSM, resource budget
  design_considerations.md   Design decisions with rejected alternatives
  decrypt_design.md          Equivalent inverse cipher derivation
  bring_up_journal.md        Debugging narrative, phase by phase
rtl/                         15 modules (see table above)
sim/                         11 testbenches
python_model/
  generate_vectors.py        Golden-reference vector generator
xdc/                         Arty A7 pin constraints
```

## Running the tests

```bash
cd sim

# core, encrypt
iverilog -o a.vvp tb_aes128_core.v ../rtl/aes128_core.v ../rtl/key_expansion.v \
  ../rtl/g.v ../rtl/rcon_rom.v ../rtl/sbox.v ../rtl/shift_rows.v \
  ../rtl/mix_columns.v ../rtl/add_round_key.v ../rtl/inv_sbox.v \
  ../rtl/inv_shift_rows.v ../rtl/inv_mix_columns.v && vvp a.vvp

# core, decrypt (KAT + round-trip + encrypt regression)
iverilog -o b.vvp tb_aes128_core_decrypt.v ../rtl/aes128_core.v \
  ../rtl/key_expansion.v ../rtl/g.v ../rtl/rcon_rom.v ../rtl/sbox.v \
  ../rtl/shift_rows.v ../rtl/mix_columns.v ../rtl/add_round_key.v \
  ../rtl/inv_sbox.v ../rtl/inv_shift_rows.v ../rtl/inv_mix_columns.v && vvp b.vvp

# full system, UART in -> core -> UART out
iverilog -o c.vvp tb_aes128_top.v ../rtl/aes128_top.v ../rtl/aes128_core.v \
  ../rtl/key_expansion.v ../rtl/g.v ../rtl/rcon_rom.v ../rtl/sbox.v \
  ../rtl/shift_rows.v ../rtl/mix_columns.v ../rtl/add_round_key.v \
  ../rtl/inv_sbox.v ../rtl/inv_shift_rows.v ../rtl/inv_mix_columns.v \
  ../rtl/uart_tx.v ../rtl/uart_rx.v && vvp c.vvp
```

## References

FIPS PUB 197 is the primary reference throughout - every module header cites the
relevant section. NIST SP 800-38A supplied additional verification vectors.
