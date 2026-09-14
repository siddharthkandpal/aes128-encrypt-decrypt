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


reg [7:0] rom_sbox_inv [0:255];
assign out_byte = rom_sbox_inv[in_byte];


initial
begin
    rom_sbox_inv[8'h00] = 8'h52; rom_sbox_inv[8'h01] = 8'h09; rom_sbox_inv[8'h02] = 8'h6a; rom_sbox_inv[8'h03] = 8'hd5; rom_sbox_inv[8'h04] = 8'h30; rom_sbox_inv[8'h05] = 8'h36; rom_sbox_inv[8'h06] = 8'ha5; rom_sbox_inv[8'h07] = 8'h38; rom_sbox_inv[8'h08] = 8'hbf; rom_sbox_inv[8'h09] = 8'h40; rom_sbox_inv[8'h0a] = 8'ha3; rom_sbox_inv[8'h0b] = 8'h9e; rom_sbox_inv[8'h0c] = 8'h81; rom_sbox_inv[8'h0d] = 8'hf3; rom_sbox_inv[8'h0e] = 8'hd7; rom_sbox_inv[8'h0f] = 8'hfb;
    rom_sbox_inv[8'h10] = 8'h7c; rom_sbox_inv[8'h11] = 8'he3; rom_sbox_inv[8'h12] = 8'h39; rom_sbox_inv[8'h13] = 8'h82; rom_sbox_inv[8'h14] = 8'h9b; rom_sbox_inv[8'h15] = 8'h2f; rom_sbox_inv[8'h16] = 8'hff; rom_sbox_inv[8'h17] = 8'h87; rom_sbox_inv[8'h18] = 8'h34; rom_sbox_inv[8'h19] = 8'h8e; rom_sbox_inv[8'h1a] = 8'h43; rom_sbox_inv[8'h1b] = 8'h44; rom_sbox_inv[8'h1c] = 8'hc4; rom_sbox_inv[8'h1d] = 8'hde; rom_sbox_inv[8'h1e] = 8'he9; rom_sbox_inv[8'h1f] = 8'hcb;
    rom_sbox_inv[8'h20] = 8'h54; rom_sbox_inv[8'h21] = 8'h7b; rom_sbox_inv[8'h22] = 8'h94; rom_sbox_inv[8'h23] = 8'h32; rom_sbox_inv[8'h24] = 8'ha6; rom_sbox_inv[8'h25] = 8'hc2; rom_sbox_inv[8'h26] = 8'h23; rom_sbox_inv[8'h27] = 8'h3d; rom_sbox_inv[8'h28] = 8'hee; rom_sbox_inv[8'h29] = 8'h4c; rom_sbox_inv[8'h2a] = 8'h95; rom_sbox_inv[8'h2b] = 8'h0b; rom_sbox_inv[8'h2c] = 8'h42; rom_sbox_inv[8'h2d] = 8'hfa; rom_sbox_inv[8'h2e] = 8'hc3; rom_sbox_inv[8'h2f] = 8'h4e;
    rom_sbox_inv[8'h30] = 8'h08; rom_sbox_inv[8'h31] = 8'h2e; rom_sbox_inv[8'h32] = 8'ha1; rom_sbox_inv[8'h33] = 8'h66; rom_sbox_inv[8'h34] = 8'h28; rom_sbox_inv[8'h35] = 8'hd9; rom_sbox_inv[8'h36] = 8'h24; rom_sbox_inv[8'h37] = 8'hb2; rom_sbox_inv[8'h38] = 8'h76; rom_sbox_inv[8'h39] = 8'h5b; rom_sbox_inv[8'h3a] = 8'ha2; rom_sbox_inv[8'h3b] = 8'h49; rom_sbox_inv[8'h3c] = 8'h6d; rom_sbox_inv[8'h3d] = 8'h8b; rom_sbox_inv[8'h3e] = 8'hd1; rom_sbox_inv[8'h3f] = 8'h25;
    rom_sbox_inv[8'h40] = 8'h72; rom_sbox_inv[8'h41] = 8'hf8; rom_sbox_inv[8'h42] = 8'hf6; rom_sbox_inv[8'h43] = 8'h64; rom_sbox_inv[8'h44] = 8'h86; rom_sbox_inv[8'h45] = 8'h68; rom_sbox_inv[8'h46] = 8'h98; rom_sbox_inv[8'h47] = 8'h16; rom_sbox_inv[8'h48] = 8'hd4; rom_sbox_inv[8'h49] = 8'ha4; rom_sbox_inv[8'h4a] = 8'h5c; rom_sbox_inv[8'h4b] = 8'hcc; rom_sbox_inv[8'h4c] = 8'h5d; rom_sbox_inv[8'h4d] = 8'h65; rom_sbox_inv[8'h4e] = 8'hb6; rom_sbox_inv[8'h4f] = 8'h92;
    rom_sbox_inv[8'h50] = 8'h6c; rom_sbox_inv[8'h51] = 8'h70; rom_sbox_inv[8'h52] = 8'h48; rom_sbox_inv[8'h53] = 8'h50; rom_sbox_inv[8'h54] = 8'hfd; rom_sbox_inv[8'h55] = 8'hed; rom_sbox_inv[8'h56] = 8'hb9; rom_sbox_inv[8'h57] = 8'hda; rom_sbox_inv[8'h58] = 8'h5e; rom_sbox_inv[8'h59] = 8'h15; rom_sbox_inv[8'h5a] = 8'h46; rom_sbox_inv[8'h5b] = 8'h57; rom_sbox_inv[8'h5c] = 8'ha7; rom_sbox_inv[8'h5d] = 8'h8d; rom_sbox_inv[8'h5e] = 8'h9d; rom_sbox_inv[8'h5f] = 8'h84;
    rom_sbox_inv[8'h60] = 8'h90; rom_sbox_inv[8'h61] = 8'hd8; rom_sbox_inv[8'h62] = 8'hab; rom_sbox_inv[8'h63] = 8'h00; rom_sbox_inv[8'h64] = 8'h8c; rom_sbox_inv[8'h65] = 8'hbc; rom_sbox_inv[8'h66] = 8'hd3; rom_sbox_inv[8'h67] = 8'h0a; rom_sbox_inv[8'h68] = 8'hf7; rom_sbox_inv[8'h69] = 8'he4; rom_sbox_inv[8'h6a] = 8'h58; rom_sbox_inv[8'h6b] = 8'h05; rom_sbox_inv[8'h6c] = 8'hb8; rom_sbox_inv[8'h6d] = 8'hb3; rom_sbox_inv[8'h6e] = 8'h45; rom_sbox_inv[8'h6f] = 8'h06;
    rom_sbox_inv[8'h70] = 8'hd0; rom_sbox_inv[8'h71] = 8'h2c; rom_sbox_inv[8'h72] = 8'h1e; rom_sbox_inv[8'h73] = 8'h8f; rom_sbox_inv[8'h74] = 8'hca; rom_sbox_inv[8'h75] = 8'h3f; rom_sbox_inv[8'h76] = 8'h0f; rom_sbox_inv[8'h77] = 8'h02; rom_sbox_inv[8'h78] = 8'hc1; rom_sbox_inv[8'h79] = 8'haf; rom_sbox_inv[8'h7a] = 8'hbd; rom_sbox_inv[8'h7b] = 8'h03; rom_sbox_inv[8'h7c] = 8'h01; rom_sbox_inv[8'h7d] = 8'h13; rom_sbox_inv[8'h7e] = 8'h8a; rom_sbox_inv[8'h7f] = 8'h6b;
    rom_sbox_inv[8'h80] = 8'h3a; rom_sbox_inv[8'h81] = 8'h91; rom_sbox_inv[8'h82] = 8'h11; rom_sbox_inv[8'h83] = 8'h41; rom_sbox_inv[8'h84] = 8'h4f; rom_sbox_inv[8'h85] = 8'h67; rom_sbox_inv[8'h86] = 8'hdc; rom_sbox_inv[8'h87] = 8'hea; rom_sbox_inv[8'h88] = 8'h97; rom_sbox_inv[8'h89] = 8'hf2; rom_sbox_inv[8'h8a] = 8'hcf; rom_sbox_inv[8'h8b] = 8'hce; rom_sbox_inv[8'h8c] = 8'hf0; rom_sbox_inv[8'h8d] = 8'hb4; rom_sbox_inv[8'h8e] = 8'he6; rom_sbox_inv[8'h8f] = 8'h73;
    rom_sbox_inv[8'h90] = 8'h96; rom_sbox_inv[8'h91] = 8'hac; rom_sbox_inv[8'h92] = 8'h74; rom_sbox_inv[8'h93] = 8'h22; rom_sbox_inv[8'h94] = 8'he7; rom_sbox_inv[8'h95] = 8'had; rom_sbox_inv[8'h96] = 8'h35; rom_sbox_inv[8'h97] = 8'h85; rom_sbox_inv[8'h98] = 8'he2; rom_sbox_inv[8'h99] = 8'hf9; rom_sbox_inv[8'h9a] = 8'h37; rom_sbox_inv[8'h9b] = 8'he8; rom_sbox_inv[8'h9c] = 8'h1c; rom_sbox_inv[8'h9d] = 8'h75; rom_sbox_inv[8'h9e] = 8'hdf; rom_sbox_inv[8'h9f] = 8'h6e;
    rom_sbox_inv[8'ha0] = 8'h47; rom_sbox_inv[8'ha1] = 8'hf1; rom_sbox_inv[8'ha2] = 8'h1a; rom_sbox_inv[8'ha3] = 8'h71; rom_sbox_inv[8'ha4] = 8'h1d; rom_sbox_inv[8'ha5] = 8'h29; rom_sbox_inv[8'ha6] = 8'hc5; rom_sbox_inv[8'ha7] = 8'h89; rom_sbox_inv[8'ha8] = 8'h6f; rom_sbox_inv[8'ha9] = 8'hb7; rom_sbox_inv[8'haa] = 8'h62; rom_sbox_inv[8'hab] = 8'h0e; rom_sbox_inv[8'hac] = 8'haa; rom_sbox_inv[8'had] = 8'h18; rom_sbox_inv[8'hae] = 8'hbe; rom_sbox_inv[8'haf] = 8'h1b;
    rom_sbox_inv[8'hb0] = 8'hfc; rom_sbox_inv[8'hb1] = 8'h56; rom_sbox_inv[8'hb2] = 8'h3e; rom_sbox_inv[8'hb3] = 8'h4b; rom_sbox_inv[8'hb4] = 8'hc6; rom_sbox_inv[8'hb5] = 8'hd2; rom_sbox_inv[8'hb6] = 8'h79; rom_sbox_inv[8'hb7] = 8'h20; rom_sbox_inv[8'hb8] = 8'h9a; rom_sbox_inv[8'hb9] = 8'hdb; rom_sbox_inv[8'hba] = 8'hc0; rom_sbox_inv[8'hbb] = 8'hfe; rom_sbox_inv[8'hbc] = 8'h78; rom_sbox_inv[8'hbd] = 8'hcd; rom_sbox_inv[8'hbe] = 8'h5a; rom_sbox_inv[8'hbf] = 8'hf4;
    rom_sbox_inv[8'hc0] = 8'h1f; rom_sbox_inv[8'hc1] = 8'hdd; rom_sbox_inv[8'hc2] = 8'ha8; rom_sbox_inv[8'hc3] = 8'h33; rom_sbox_inv[8'hc4] = 8'h88; rom_sbox_inv[8'hc5] = 8'h07; rom_sbox_inv[8'hc6] = 8'hc7; rom_sbox_inv[8'hc7] = 8'h31; rom_sbox_inv[8'hc8] = 8'hb1; rom_sbox_inv[8'hc9] = 8'h12; rom_sbox_inv[8'hca] = 8'h10; rom_sbox_inv[8'hcb] = 8'h59; rom_sbox_inv[8'hcc] = 8'h27; rom_sbox_inv[8'hcd] = 8'h80; rom_sbox_inv[8'hce] = 8'hec; rom_sbox_inv[8'hcf] = 8'h5f;
    rom_sbox_inv[8'hd0] = 8'h60; rom_sbox_inv[8'hd1] = 8'h51; rom_sbox_inv[8'hd2] = 8'h7f; rom_sbox_inv[8'hd3] = 8'ha9; rom_sbox_inv[8'hd4] = 8'h19; rom_sbox_inv[8'hd5] = 8'hb5; rom_sbox_inv[8'hd6] = 8'h4a; rom_sbox_inv[8'hd7] = 8'h0d; rom_sbox_inv[8'hd8] = 8'h2d; rom_sbox_inv[8'hd9] = 8'he5; rom_sbox_inv[8'hda] = 8'h7a; rom_sbox_inv[8'hdb] = 8'h9f; rom_sbox_inv[8'hdc] = 8'h93; rom_sbox_inv[8'hdd] = 8'hc9; rom_sbox_inv[8'hde] = 8'h9c; rom_sbox_inv[8'hdf] = 8'hef;
    rom_sbox_inv[8'he0] = 8'ha0; rom_sbox_inv[8'he1] = 8'he0; rom_sbox_inv[8'he2] = 8'h3b; rom_sbox_inv[8'he3] = 8'h4d; rom_sbox_inv[8'he4] = 8'hae; rom_sbox_inv[8'he5] = 8'h2a; rom_sbox_inv[8'he6] = 8'hf5; rom_sbox_inv[8'he7] = 8'hb0; rom_sbox_inv[8'he8] = 8'hc8; rom_sbox_inv[8'he9] = 8'heb; rom_sbox_inv[8'hea] = 8'hbb; rom_sbox_inv[8'heb] = 8'h3c; rom_sbox_inv[8'hec] = 8'h83; rom_sbox_inv[8'hed] = 8'h53; rom_sbox_inv[8'hee] = 8'h99; rom_sbox_inv[8'hef] = 8'h61;
    rom_sbox_inv[8'hf0] = 8'h17; rom_sbox_inv[8'hf1] = 8'h2b; rom_sbox_inv[8'hf2] = 8'h04; rom_sbox_inv[8'hf3] = 8'h7e; rom_sbox_inv[8'hf4] = 8'hba; rom_sbox_inv[8'hf5] = 8'h77; rom_sbox_inv[8'hf6] = 8'hd6; rom_sbox_inv[8'hf7] = 8'h26; rom_sbox_inv[8'hf8] = 8'he1; rom_sbox_inv[8'hf9] = 8'h69; rom_sbox_inv[8'hfa] = 8'h14; rom_sbox_inv[8'hfb] = 8'h63; rom_sbox_inv[8'hfc] = 8'h55; rom_sbox_inv[8'hfd] = 8'h21; rom_sbox_inv[8'hfe] = 8'h0c; rom_sbox_inv[8'hff] = 8'h7d;
end

endmodule
