#!/usr/bin/env python3
"""
generate_vectors.py

Golden-reference vector generator for the AES-128 RTL project.

Uses the `cryptography` package (a trusted, independently-verified AES
implementation) as the oracle rather than a hand-rolled Python AES -- the
point of this project is to get the *hardware* implementation right, and you
want a reference that you are not simultaneously debugging. If you also want
to write your own pure-Python AES-128 as a second learning exercise, do it in
a separate file (e.g. python_model/aes_from_scratch.py) and cross-check IT
against this script's output too.

Output: python_model/vectors.mem, one test case per 3 lines of hex
(key / plaintext / ciphertext), consumed by sim/tb_aes128_core.v via
$readmemh.

Usage:
    pip install cryptography --break-system-packages   # if not already installed
    python3 generate_vectors.py
"""

import os
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

# FIPS-197 Appendix B known-answer test vector -- always vector #0.
FIPS197_KEY = bytes.fromhex("000102030405060708090a0b0c0d0e0f")
FIPS197_PT  = bytes.fromhex("00112233445566778899aabbccddeeff")

NUM_RANDOM_VECTORS = 32
OUTPUT_PATH = os.path.join(os.path.dirname(__file__), "vectors.mem")


def encrypt_block(key: bytes, plaintext: bytes) -> bytes:
    # Raw single-block AES-128 (ECB mode with no padding is exactly a
    # single-block cipher call -- fine here since we only ever encrypt
    # one 16-byte block per vector).
    encryptor = Cipher(algorithms.AES128(key), modes.ECB()).encryptor()
    return encryptor.update(plaintext) + encryptor.finalize()


def main():
    vectors = []

    # Vector 0: FIPS-197 known-answer test.
    ct = encrypt_block(FIPS197_KEY, FIPS197_PT)
    vectors.append((FIPS197_KEY, FIPS197_PT, ct))
    assert ct.hex() == "69c4e0d86a7b0430d8cdb78070b4c55a", \
        "FIPS-197 vector mismatch -- PyCryptodome install is suspect."

    # Vectors 1..N: random key/plaintext pairs.
    for _ in range(NUM_RANDOM_VECTORS):
        key = os.urandom(16)
        pt = os.urandom(16)
        ct = encrypt_block(key, pt)
        vectors.append((key, pt, ct))

    with open(OUTPUT_PATH, "w") as f:
        for key, pt, ct in vectors:
            f.write(f"{key.hex()}\n{pt.hex()}\n{ct.hex()}\n")

    print(f"Wrote {len(vectors)} vectors to {OUTPUT_PATH}")
    print(f"Vector 0 (FIPS-197 KAT): key={FIPS197_KEY.hex()} "
          f"pt={FIPS197_PT.hex()} ct={vectors[0][2].hex()}")


if __name__ == "__main__":
    main()
