// inv_sbox.v
// Inverse S-box: single-byte substitution used by InvSubBytes during
// decryption. This is the inverse mapping of sbox.v, NOT the same table
// run "backwards" — build a genuine inverse table/circuit.
//
// If you built sbox.v with the composite-field approach, inv_sbox.v shares
// the GF(2^8) inversion step with sbox.v (inversion is its own inverse) but
// applies the inverse affine transform first, then inversion.
//
// Reference: FIPS-197, Section 5.3.2.

module inv_sbox (
    input  wire [7:0] in_byte,
    output wire [7:0] out_byte
);

    // TODO: implement inverse substitution.

endmodule
