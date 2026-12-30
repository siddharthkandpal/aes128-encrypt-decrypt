# AES-128 Encrypt/Decrypt Core

AES-128 in Verilog, written from FIPS-197 rather than dropped in as an IP core,
then taken onto an FPGA through timing closure and hardware debug.

Target: Digilent Arty A7-35T (Artix-7), STM32F429 host over UART at 115200 baud.
Encrypt and decrypt both complete and verified, selected by SW0.

| | |
|---|---|
| RTL modules | 15 |
| Testbenches | 11, all passing |
| Cycles per block | 11 (one shared datapath, not unrolled) |
| Clock | 100 MHz, no divider |
| First build | **WNS -15.645 ns**, 805 failing endpoints |
| After restructure | **timing closed at 100 MHz**, 0 failing endpoints |

## Verification

| Bench | Scope | Result |
|---|---|---|
| `tb_aes128_top` | Full system, UART in to UART out, 5 vectors each direction | **10/10** |
| `tb_aes128_core_decrypt` | KAT + round-trip + encrypt regression | 9/9 |
| `tb_aes128_core` | Core encrypt, known-answer vectors | 3/3 |
| `tb_key_expansion` | All 11 round keys, 2 cipher keys incl. reload | 22/22 |
| `tb_inv_mix_columns` | Round-trip against `mix_columns` | 5/5 |
| 6 unit benches | `shift_rows`, `inv_shift_rows`, `mix_columns`, `add_round_key`, `uart_tx`, `uart_rx` | pass |

Vectors come from FIPS-197 Appendix B and NIST SP 800-38A F.1.1, not
self-generated expected values.

Decrypt is checked **two independent ways per vector**. A round-trip alone passes
even if encrypt and decrypt share an identical bug; the known-answer check against
published ciphertext rules that out.

## Timing closure

| | |
|---|---|
| Worst negative slack | -15.645 ns against a 10 ns period |
| Failing endpoints | 805 |
| Logic delay | 8.220 ns |
| Net delay | 17.274 ns |
| Total path | 25.494 ns |
| Logic levels | ~40 |

Vivado's intra-clock report traced it to `key_expansion.v`, which computed all 44
words combinationally. Restructured to one round key per clock through a single
reusable `g`/`rcon_rom` pair, collapsing per-edge depth to one word of logic.
Cost ~11 cycles per key load. The alternative was a 25 MHz clock divider.

## Two other hardware findings

**A bug class simulation cannot catch.** Vivado implicitly declares a 1-bit net
for any identifier used before its declaration, silently truncating a 128-bit
signal in the netlist while Icarus elaborates it correctly and simulates clean.
Hit `state_reg`, `state`, `rx_data`. Found in `Synth 8-6901` / `8-8895` warnings,
not waveforms. Every module now declares before first use.

**Bisecting a bug that wouldn't reproduce in simulation.** Ciphertext came back
corrupted while simulation passed and timing closed. `loopback_test_top.v`
jumpers the FPGA's own TX to its own RX with identical UART parameters, so it
validates the same divisor arithmetic. It passed, clearing the whole FPGA-side
UART path and isolating the fault to the STM32 link.

## Architecture

```
IDLE -> LOAD -> WAIT_KEY -> INIT_ROUND -> ROUNDS x9 -> FINAL_ROUND -> DONE
```

One datapath reused across all 11 rounds with `state_reg` as the feedback
register - roughly a tenth the area of unrolling, at 11 cycles per block instead
of 1. Throughput was never the constraint: one UART byte is 8,680 clocks, the
encryption itself is ~12.

`WAIT_KEY` exists because the key schedule is pipelined, so `round_key` is not
valid instantly and the core blocks on `key_ready`.

### Decryption: equivalent inverse cipher

Decrypt uses the equivalent inverse cipher (FIPS-197 section 5.3.5), not the
straight inverse, so both directions share one datapath topology.

The straight inverse puts `AddRoundKey` at the front of the decrypt round while
encrypt has it at the back, so the XOR stage would physically move with
direction. The equivalent inverse uses linearity, `IMC(S ^ K) = IMC(S) ^ IMC(K)`,
to swap the XOR past the mixing stage. Decrypt becomes `ISB -> ISR -> IMC -> ^K'`,
structurally identical to encrypt's `SB -> SR -> MC -> ^K`.

Cost: round keys 1-9 must themselves pass through InvMixColumns, so
`inv_mix_columns` is **instantiated twice** - once on the state path, once on the
key path. Both results are needed in the same cycle and the module is
combinational, so one instance cannot serve both. Keys 0 and 10 sit outside the
round loop and are used raw, which is what the `round_index != 0 && != 10` guard
encodes.

Derivation in [`docs/decrypt_design.md`](docs/decrypt_design.md).

## Modules

| Module | Role |
|---|---|
| `sbox.v` / `inv_sbox.v` | SubBytes and inverse, 256-entry ROMs. The only nonlinear step. |
| `shift_rows.v` / `inv_shift_rows.v` | Cyclic row shifts, pure rewiring. Row 2 is self-inverse. |
| `mix_columns.v` / `inv_mix_columns.v` | GF(2^8) column mixing. Forward needs x1/x2/x3; inverse needs x9/x11/x13/x14, built from chained `xtime`. |
| `add_round_key.v` | `state ^ round_key`. Self-inverse, one module serves both directions. |
| `key_expansion.v` | Pipelined, one round key per clock. Raises `key_ready` when all 11 are valid. |
| `g.v` | RotWord + SubWord + Rcon. A module, not a function, since functions cannot instantiate `sbox`. |
| `rcon_rom.v` | Round constants `01,02,04,08,10,20,40,80,1B,36`. |
| `aes128_core.v` | Round FSM and datapath. Both transform chains run in parallel; one mux selects direction. |
| `uart_tx.v` / `uart_rx.v` | Byte-level UART. RX is 16x oversampled with a two-flop synchroniser, since the STM32 has its own oscillator. |
| `aes128_top.v` | Board wrapper. RX collector, auto-trigger, TX sequencer, `mode` on SW0. |
| `loopback_test_top.v` | FPGA UART self-test for hardware bisection. |

## Hardware

32 bytes in: 16-byte key then 16-byte payload, MSB-first, unframed. Arrival of
the 32nd byte is the start trigger. 16 bytes stream back.

```
STM32 PA2 (USART2_TX) --> Pmod JD pin 2  (uart_rx)
STM32 PA3 (USART2_RX) <-- Pmod JD pin 1  (uart_tx)
SW0                       mode: 0 encrypt, 1 decrypt
```

100 MHz oscillator on E3. Divisors derived at elaboration:
`DIVISOR = 100e6 / 115200 = 868` for TX, `TICKS_PER_BIT = 100e6 / (115200*16) = 54`
for oversampled RX.

## Known open items

- **STM32 link corruption.** The host receives a repeating byte pattern instead
  of ciphertext. Simulation passes, timing closes, FPGA loopback passes, so the
  fault is in the STM32 firmware or the link, not the FPGA. Not root-caused.
- **Timing not re-verified since decrypt was added.** The 100 MHz closure was
  measured encrypt-only, and `inv_mix_columns` is roughly twice the logic depth
  of `mix_columns`.
- **No post-synthesis PPA.** FPGA utilisation only, no standard-cell area or
  power, no gate-level sim of the synthesised netlist.

## Layout

```
rtl/            15 modules
sim/            11 testbenches
docs/           architecture, design decisions, decrypt derivation, bring-up journal
python_model/   vector generator (uses the `cryptography` library as the oracle)
xdc/            Arty A7 pin constraints
```

## Running the tests

Needs `iverilog`. The `-s` flag picks the top, since `rtl/` has several.

```bash
# any single bench
iverilog -g2012 -s tb_aes128_core -o sim.vvp rtl/*.v sim/tb_aes128_core.v && vvp sim.vvp

# all eleven
for tb in add_round_key shift_rows inv_shift_rows mix_columns inv_mix_columns \
          key_expansion aes128_core aes128_core_decrypt uart_rx uart_tx aes128_top; do
  iverilog -g2012 -s tb_$tb -o /tmp/$tb.vvp rtl/*.v sim/tb_$tb.v && vvp /tmp/$tb.vvp
done
```

## References

FIPS PUB 197 is the primary reference throughout - every module header cites the
relevant section. NIST SP 800-38A supplied additional verification vectors.
