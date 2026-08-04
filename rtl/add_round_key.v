// add_round_key.v
// AddRoundKey: bytewise XOR of the state with a 128-bit round key.
// Its own inverse (XOR is self-inverse) — used identically in both the
// encryption and decryption datapaths.
//
// Reference: FIPS-197, Section 5.1.4.

module add_round_key (
    input  wire [127:0] state_in,
    input  wire [127:0] round_key,
    output wire [127:0] state_out
);

//XOR the input with the round key for the initial rounds and the ones ahead
assign state_out = state_in ^ round_key;  	

endmodule
