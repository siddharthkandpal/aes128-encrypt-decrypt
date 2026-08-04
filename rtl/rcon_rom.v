// rcon_rom.v
// Round constants Rcon[1..10] used by key_expansion.v. Rcon[i] is a word
// with only the most-significant byte nonzero: that byte is
// x^(i-1) in GF(2^8), i.e. 01,02,04,08,10,20,40,80,1B,36 for i=1..10.
//
// Reference: FIPS-197, Section 5.2.

module rcon_rom (
    input  wire [3:0] round_index,  // 1..10 (0 unused)
    output wire [7:0] rcon_byte
);

    // TODO: implement lookup (case statement or small ROM).

endmodule
