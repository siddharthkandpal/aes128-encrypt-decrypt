# Decrypt Path Design - Equivalent Inverse Cipher

**Decision: the equivalent inverse cipher (FIPS-197 §5.3.5).**

This document records that decision, derives it from first principles, and explains the
hardware consequences - in particular why `inv_mix_columns` is instantiated **twice**.

Notation used throughout: `⊕` is XOR (addition in GF(2⁸)). `SB`/`SR`/`MC` are SubBytes,
ShiftRows, MixColumns. `ISB`/`ISR`/`IMC` are their inverses. `K_i` is round key `i` as
produced by `key_expansion.v`. `S_i` is the state after round `i`.

---

## 1. Why decryption isn't "the FSM run backwards"

The encrypt round, for middle rounds `1 ≤ i ≤ 9`:

```
S_i = MC(SR(SB(S_{i-1}))) ⊕ K_i
```

with the boundaries:

```
S_0 = P ⊕ K_0                        (INIT_ROUND)
C   = SR(SB(S_9)) ⊕ K_10             (FINAL_ROUND - no MixColumns)
```

To invert a middle round, solve for `S_{i-1}`, undoing each operation in the reverse of
the order it was applied:

```
S_i ⊕ K_i        = MC(SR(SB(S_{i-1})))
IMC(S_i ⊕ K_i)   = SR(SB(S_{i-1}))          apply IMC, since IMC(MC(x)) = x
ISR(IMC(S_i ⊕ K_i)) = SB(S_{i-1})
ISB(ISR(IMC(S_i ⊕ K_i))) = S_{i-1}
```

So the **straight (natural) inverse cipher** round is:

```
S_{i-1} = ISB(ISR(IMC(S_i ⊕ K_i)))
```

Read in execution order (innermost first): **AddRoundKey → IMC → ISR → ISB**. The round
key is used completely raw. This is the direct algebraic inverse and needs no key
transform at all.

## 2. Why we don't build the straight version

Compare the two round bodies:

| | Operation order within a round |
|---|---|
| Encrypt | `SB → SR → MC → AddRoundKey` |
| Straight inverse | `AddRoundKey → IMC → ISR → ISB` |

`AddRoundKey` sits at the **end** of the encrypt round and at the **front** of the
straight-inverse round. In a shared datapath that means the XOR stage physically moves
depending on direction - `round_key_xor_in` would need to be routed from a different
point in the chain for encrypt vs. decrypt, and the mux structure stops being a simple
"pick forward or inverse transform" per stage.

The equivalent inverse cipher exists to eliminate exactly that asymmetry.

## 3. The linearity property (the whole trick)

`MC` and `IMC` are matrix multiplies over GF(2⁸). Multiplication distributes over XOR,
so the whole transform does too. Proof for one output byte of `IMC`, whose row is
`[0e 0b 0d 09]`:

```
IMC(X)₀ = 0e·x₀ ⊕ 0b·x₁ ⊕ 0d·x₂ ⊕ 09·x₃
```

Substitute `xⱼ = aⱼ ⊕ kⱼ`:

```
IMC(A ⊕ K)₀ = 0e·(a₀⊕k₀) ⊕ 0b·(a₁⊕k₁) ⊕ 0d·(a₂⊕k₂) ⊕ 09·(a₃⊕k₃)

            = (0e·a₀ ⊕ 0e·k₀) ⊕ (0b·a₁ ⊕ 0b·k₁)
              ⊕ (0d·a₂ ⊕ 0d·k₂) ⊕ (09·a₃ ⊕ 09·k₃)      distribute each product

            = (0e·a₀ ⊕ 0b·a₁ ⊕ 0d·a₂ ⊕ 09·a₃)
              ⊕ (0e·k₀ ⊕ 0b·k₁ ⊕ 0d·k₂ ⊕ 09·k₃)        regroup (XOR is commutative
                                                        and associative)

            = IMC(A)₀ ⊕ IMC(K)₀
```

The same holds for all 16 output bytes, since every row of the matrix is a rotation of
the same four constants. Therefore:

```
IMC(A ⊕ K) = IMC(A) ⊕ IMC(K)                                    (★)
```

This is the same distributive property used to build `mul9`/`mul11`/`mul13`/`mul14` out
of chained `xtime` calls in `inv_mix_columns.v`, just applied at the whole-transform
level instead of the single-multiplier level.

## 4. Applying (★) to move AddRoundKey to the end

Written as a full loop, the straight inverse cipher is:

```
S = C ⊕ K_10
for i = 9 downto 1:
    S = ISB(ISR(S))
    S = S ⊕ K_i           ─┐  apply (★) to swap
    S = IMC(S)            ─┘  these two lines
S = ISB(ISR(S))
S = S ⊕ K_0
P = S
```

The two marked lines compute `IMC(S ⊕ K_i)`. By (★) that equals
`IMC(S) ⊕ IMC(K_i)`. Define the **decrypt round key**:

```
K'_i = IMC(K_i)
```

and the loop becomes:

```
S = C ⊕ K_10                          ← K_10 raw
for i = 9 downto 1:
    S = ISB(ISR(S))
    S = IMC(S)
    S = S ⊕ K'_i                      ← transformed key, AddRoundKey now LAST
S = ISB(ISR(S))
S = S ⊕ K_0                           ← K_0 raw
P = S
```

Round body is now `ISB → ISR → IMC → AddRoundKey`, structurally identical to encrypt's
`SB → SR → MC → AddRoundKey`. Same output, same number of operations on the state -
the only addition is the key transform.

Two boundary keys fall **outside** the loop and are therefore used **raw**:
`K_10` (first) and `K_0` (last). Only `K_1 ... K_9` get the `IMC` treatment.

> Note: `ISB` and `ISR` commute - `ISR` is a positional permutation and `ISB` is a
> bytewise substitution, so neither affects the other's operand. The RTL applies
> `inv_sbox` first, then `inv_shift_rows`, matching the encrypt chain's shape; the
> opposite order is equally valid.

## 5. Why `inv_mix_columns` is instantiated twice

Look at the round body's final two operations:

```
S ← IMC(S) ⊕ IMC(K_i)
     ▲         ▲
     │         └── operand 2: the round key
     └──────────── operand 1: the state
```

Equation (★) contains **two applications of `IMC` to two different operands**, and both
results are needed **in the same clock cycle** to produce that cycle's `ark_result`.
`inv_mix_columns` is purely combinational and stateless, so there is no way to reuse one
physical instance for both without time-multiplexing it - which would cost an extra
cycle per round plus input muxing, to save one block of combinational logic. Not worth
it. Two instances:

| Instance | Input | Output | Used when |
|---|---|---|---|
| State path | `inv_shift_rows_result` | `inv_mix_columns_result` | decrypt, `ROUNDS` (bypassed in `FINAL_ROUND`) |
| Key path | `current_round_key` | `decrypted_round_key` | decrypt, `round_index` 1-9 only |

This is the price of the equivalent inverse cipher: **one extra combinational
`inv_mix_columns` block, bought in exchange for a datapath topology that is identical in
both directions.** The straight inverse cipher would need only one `IMC` instance, but
would pay in mux complexity and a direction-dependent datapath shape instead.

### Key-path mux condition

```verilog
round_key_for_ark = (decrypt && round_index != 0 && round_index != 10)
                  ? decrypted_round_key    // K'_i = IMC(K_i), i = 1..9
                  : current_round_key;     // K_10, K_0, and all encrypt keys, raw
```

The `!= 0 && != 10` guard is the direct hardware expression of "the boundary keys sit
outside the loop." `key_expansion.v` itself is untouched and direction-agnostic - it
produces `K_0 ... K_10` identically either way, and decrypt simply reads that same array
in the opposite order with this transform applied on the way out.

## 6. FSM mapping

Same states, same sequence, both directions. Only `round_index` behaves differently.

| State | Encrypt | Decrypt |
|---|---|---|
| `WAIT_KEY` | seed `round_index = 0` | seed `round_index = 10` |
| `INIT_ROUND` | AddRoundKey(`K_0`), then → `1` | AddRoundKey(`K_10`), then → `9` |
| `ROUNDS` | `round_index + 1`, exit at `== 9` | `round_index - 1`, exit at `== 1` |
| `FINAL_ROUND` | uses `K_10`, holds `10` | uses `K_0`, holds `0` |
| `DONE` | clears to 0 (overwritten by next `WAIT_KEY`) | same |

Nine `ROUNDS` iterations in both directions: encrypt walks `1→9`, decrypt walks `9→1`.

`round_key_xor_in` selects the datapath source, and needs `decrypt` in two of its three
branches:

```verilog
round_key_xor_in =
    (state == INIT_ROUND)  ? state_reg                                        // both
  : (state == FINAL_ROUND) ? (decrypt ? inv_shift_rows_result : shift_rows_result)
  :                          (decrypt ? inv_mix_columns_result : mix_columns_result);
```

The `INIT_ROUND` branch is direction-agnostic - both directions start with a bare XOR
against the state, no transform.

## 7. Verification strategy

Each inverse module was verified against its already-trusted forward counterpart rather
than against hand-transcribed expected values:

| Module | Method | Result |
|---|---|---|
| `inv_sbox.v` | sweep all 256 bytes through `sbox → inv_sbox`, assert identity | table populated from FIPS-197 Fig. 14 |
| `inv_shift_rows.v` | fixed distinct-byte vector + hand-derived expected | pass |
| `inv_mix_columns.v` | `mix_columns → inv_mix_columns` round-trip, 5 vectors | 5/5 pass |
| Full decrypt path | encrypt a known vector, decrypt the result, assert original plaintext | *pending* |

Round-trip testing is stronger than fixed expected values here: it holds for *any*
input, so a wiring or GF(2⁸) arithmetic bug in either direction surfaces immediately,
with no dependency on transcribing a 256-entry table correctly by hand.
