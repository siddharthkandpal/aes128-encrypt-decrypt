# AES-128 Encryption — RTL from Scratch

Personal project: implement AES-128 encryption and decryption in Verilog,
from first principles, targeting a Digilent Arty A7 (Xilinx Artix-7). Goal is
depth over speed — understanding every transformation and the encrypt/decrypt
asymmetry, not just getting a black-box core to pass a testbench.

## Start here

Read [`docs/architecture.md`](docs/architecture.md) first. It has the block
diagram, module breakdown, FSM sketch, and the 2-3 week plan this repo is
structured around.

## Layout

```
docs/
  architecture.md      Design doc — read this first
rtl/
  sbox.v               Forward S-box (LUT or composite-field — your call)
  inv_sbox.v           Inverse S-box
  shift_rows.v         Forward ShiftRows
  inv_shift_rows.v     Inverse ShiftRows
  mix_columns.v        Forward MixColumns
  inv_mix_columns.v    Inverse MixColumns
  gf_mult.v            GF(2^8) multiplier used by MixColumns/InvMixColumns
  add_round_key.v      AddRoundKey (XOR, self-inverse)
  rcon_rom.v           Round constants for the key schedule
  key_expansion.v      AES-128 key schedule (11 round keys)
  aes128_core.v         Round FSM + datapath (encrypt/decrypt)
  aes128_top.v          Arty A7 board wrapper
sim/
  tb_aes128_core.v      Testbench (FIPS-197 KAT + vectors.mem sweep)
python_model/
  generate_vectors.py   Golden-reference vector generator (cryptography pkg)
  vectors.mem            Generated test vectors (regenerate anytime)
```

Every file under `rtl/` and `sim/` is currently a skeleton: correct ports and
module boundaries, with `// TODO` comments and a note on the design decision
each module involves, but no logic. That's intentional — filling them in is
the point of the exercise.

## Workflow

1. Regenerate test vectors any time: `python3 python_model/generate_vectors.py`
   (needs the `cryptography` package: `pip install cryptography`).
2. Implement `rtl/` modules bottom-up per the timeline in
   `docs/architecture.md` — leaf modules (S-box, ShiftRows, GF multiplier)
   before `aes128_core.v`.
3. Simulate `sim/tb_aes128_core.v` against the FIPS-197 vector first, then
   the full `vectors.mem` sweep, before moving to the next module.
4. Once encryption + decryption pass in simulation, bring `aes128_top.v` up
   on the Arty A7 (see architecture doc Section 8 for the resource budget —
   plenty of headroom on either the 35T or 100T).

## Reference

FIPS PUB 197 (AES specification) is the primary reference throughout — every
module's header comment cites the relevant section.
