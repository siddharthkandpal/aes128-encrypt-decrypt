// rcon_rom.v
// Round constants Rcon[1..10] used by key_expansion.v. Rcon[i] is a word
// with only the most-significant byte nonzero: that byte is
// x^(i-1) in GF(2^8), i.e. 01,02,04,08,10,20,40,80,1B,36 for i=1..10.
//
// Reference: FIPS-197, Section 5.2.

module rcon_rom (
    input  wire [3:0] round_index,  // 1..10 (0 unused)
    output wire [7:0] o_rcon_byte
);


reg[7:0] rcon_byte;
assign o_rcon_byte = rcon_byte;

    always @(*) begin
        case (round_index)
            4'd1:  rcon_byte = 8'h01;
            4'd2:  rcon_byte = 8'h02;
            4'd3:  rcon_byte = 8'h04;
            4'd4:  rcon_byte = 8'h08;
            4'd5:  rcon_byte = 8'h10;
            4'd6:  rcon_byte = 8'h20;
            4'd7:  rcon_byte = 8'h40;
            4'd8:  rcon_byte = 8'h80;
            4'd9:  rcon_byte = 8'h1B;
            4'd10: rcon_byte = 8'h36;
            default: rcon_byte = 8'h00;  // round_index = 0 (unused) or invalid
        endcase
    end


endmodule
