// inv_shift_rows.v
// Inverse ShiftRows: cyclically RIGHT-shifts row r by r bytes. Used in the
// decryption path. Same wiring idea as shift_rows.v, opposite direction.
//
// Reference: FIPS-197, Section 5.3.1.

module inv_shift_rows (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);

    // TODO: implement inverse row permutation (wiring only).

endmodule
