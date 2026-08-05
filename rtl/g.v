// g(): RotWord + SubWord (via sbox.v) + XOR Rcon into the top byte only.
// Must be a module, not a function -- functions can't instantiate other
// modules, and sbox.v is a module.
module g (
    input  wire [31:0] i_data,
    input  wire [7:0]  rcon_byte,
    output wire [31:0] o_data
);

    // RotWord: [V0,V1,V2,V3] -> [V1,V2,V3,V0]
    wire [7:0] rot0, rot1, rot2, rot3;
    assign rot0 = i_data[23:16];
    assign rot1 = i_data[15:8];
    assign rot2 = i_data[7:0];
    assign rot3 = i_data[31:24];

    // SubWord: each rotated byte through the S-box
    wire [7:0] sub0, sub1, sub2, sub3;
    sbox sbox_inst0 (.in_byte(rot0), .out_byte(sub0));
    sbox sbox_inst1 (.in_byte(rot1), .out_byte(sub1));
    sbox sbox_inst2 (.in_byte(rot2), .out_byte(sub2));
    sbox sbox_inst3 (.in_byte(rot3), .out_byte(sub3));

    // XOR Rcon into only the first (top) byte of the result
    assign o_data = {sub0 ^ rcon_byte, sub1, sub2, sub3};

endmodule
