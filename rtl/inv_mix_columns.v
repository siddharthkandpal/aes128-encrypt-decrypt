// inv_mix_columns.v
// Inverse MixColumns: multiply each column by the fixed polynomial
// {0b}x^3 + {0d}x^2 + {09}x + {0e} (mod x^4 + 1) — the inverse of the
// forward MixColumns polynomial, not a rearrangement of it.
//
// Reference: FIPS-197, Section 5.3.3.

module inv_mix_columns (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);

    // TODO: implement inverse column mixing (mult by 9, 11, 13, 14).

endmodule
