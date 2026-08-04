// gf_mult.v
// Multiplication in GF(2^8) with reduction polynomial
// x^8 + x^4 + x^3 + x + 1 (0x11B), used by mix_columns.v / inv_mix_columns.v.
//
// Design decision: a fully generic multiplier (shift-and-add "xtime" loop,
// 8 conditional xtime+xor steps) is reusable for every constant
// (2,3,9,11,13,14) but costs more logic/latency per call. Dedicated
// mult-by-2 / mult-by-3 (encryption only needs these two) are cheap enough
// to hand-derive directly from xtime(). Decryption's constants (9,11,13,14)
// are more naturally expressed as combinations of repeated xtime() + xor,
// e.g. mult14(a) = xtime(xtime(xtime(a) ^ a) ^ a).
//
// Reference: FIPS-197, Section 4.2 (xtime defined in 4.2.1).

module gf_mult (
    input  wire [7:0] a,
    input  wire [7:0] b,   // constant multiplier in practice (2,3,9,11,13,14)
    output wire [7:0] product
);

    // TODO: implement GF(2^8) multiply (or replace this generic module with
    // dedicated mult2/mult3/mult9/mult11/mult13/mult14 modules — your call,
    // note the choice in docs/architecture.md).

endmodule
