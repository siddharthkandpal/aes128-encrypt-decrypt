// key_expansion.v
// AES-128 key schedule: expands the 128-bit cipher key into 11 round keys
// (round keys 0..10, 128 bits each = 44 32-bit words total).
//
// Per-word recurrence (FIPS-197 Section 5.2):
//   w[i] = w[i-4] XOR w[i-1]                         if i mod 4 != 0
//   w[i] = w[i-4] XOR (SubWord(RotWord(w[i-1])) ^ Rcon[i/4])   if i mod 4 == 0
// where RotWord is a 1-byte left rotate and SubWord applies sbox.v to each
// byte of the word.
//
// Design: the full 44-word chain is built combinationally (all 11 round
// keys computed at once from cipher_key), then latched into a register
// array on the `load` pulse. round_key output is a combinational mux into
// that stored array based on round_index -- no recomputation needed once
// loaded.
//
// Reference: FIPS-197, Section 5.2, Figure 11.

module key_expansion (
    input  wire        clk,
    input  wire        rst_n,
    input  wire         load,        // latch new cipher key on this pulse
    input  wire [127:0] cipher_key,
    input  wire  [3:0]  round_index, // which round key to output (0..10)
    output wire [127:0] round_key
);

    // ---- Round key 0: just the raw key, split into 4 words ----
    wire [31:0] w0,w1,w2,w3;
    assign w0 = cipher_key[127:96];
    assign w1 = cipher_key[95:64];
    assign w2 = cipher_key[63:32];
    assign w3 = cipher_key[31:0];

    wire [31:0] w4,w5,w6,w7;
    wire [31:0] w8,w9,w10,w11;
    wire [31:0] w12,w13,w14,w15;
    wire [31:0] w16,w17,w18,w19;
    wire [31:0] w20,w21,w22,w23;
    wire [31:0] w24,w25,w26,w27;
    wire [31:0] w28,w29,w30,w31;
    wire [31:0] w32,w33,w34,w35;
    wire [31:0] w36,w37,w38,w39;
    wire [31:0] w40,w41,w42,w43;

    // Rcon lookups, one per round that uses g() (rounds 1..10)
    wire [7:0] rcon1;
    wire [7:0] rcon2;
    wire [7:0] rcon3;
    wire [7:0] rcon4;
    wire [7:0] rcon5;
    wire [7:0] rcon6;
    wire [7:0] rcon7;
    wire [7:0] rcon8;
    wire [7:0] rcon9;
    wire [7:0] rcon10;
    rcon_rom rcon_inst1 (.round_index(4'd1), .o_rcon_byte(rcon1));
    rcon_rom rcon_inst2 (.round_index(4'd2), .o_rcon_byte(rcon2));
    rcon_rom rcon_inst3 (.round_index(4'd3), .o_rcon_byte(rcon3));
    rcon_rom rcon_inst4 (.round_index(4'd4), .o_rcon_byte(rcon4));
    rcon_rom rcon_inst5 (.round_index(4'd5), .o_rcon_byte(rcon5));
    rcon_rom rcon_inst6 (.round_index(4'd6), .o_rcon_byte(rcon6));
    rcon_rom rcon_inst7 (.round_index(4'd7), .o_rcon_byte(rcon7));
    rcon_rom rcon_inst8 (.round_index(4'd8), .o_rcon_byte(rcon8));
    rcon_rom rcon_inst9 (.round_index(4'd9), .o_rcon_byte(rcon9));
    rcon_rom rcon_inst10 (.round_index(4'd10), .o_rcon_byte(rcon10));

    // g() instances, one per word that starts a new round key (w4,w8,...,w40)
    wire [31:0] g4;
    wire [31:0] g8;
    wire [31:0] g12;
    wire [31:0] g16;
    wire [31:0] g20;
    wire [31:0] g24;
    wire [31:0] g28;
    wire [31:0] g32;
    wire [31:0] g36;
    wire [31:0] g40;

    g g_inst4 (.i_data(w3), .rcon_byte(rcon1), .o_data(g4));
    g g_inst8 (.i_data(w7), .rcon_byte(rcon2), .o_data(g8));
    g g_inst12 (.i_data(w11), .rcon_byte(rcon3), .o_data(g12));
    g g_inst16 (.i_data(w15), .rcon_byte(rcon4), .o_data(g16));
    g g_inst20 (.i_data(w19), .rcon_byte(rcon5), .o_data(g20));
    g g_inst24 (.i_data(w23), .rcon_byte(rcon6), .o_data(g24));
    g g_inst28 (.i_data(w27), .rcon_byte(rcon7), .o_data(g28));
    g g_inst32 (.i_data(w31), .rcon_byte(rcon8), .o_data(g32));
    g g_inst36 (.i_data(w35), .rcon_byte(rcon9), .o_data(g36));
    g g_inst40 (.i_data(w39), .rcon_byte(rcon10), .o_data(g40));

    // Word chain: w4..w43
    assign w4   = w0 ^ g4;
    assign w5   = w4  ^ w1;
    assign w6   = w5  ^ w2;
    assign w7   = w6  ^ w3;

    assign w8   = w4  ^ g8;
    assign w9   = w8  ^ w5;
    assign w10  = w9  ^ w6;
    assign w11  = w10 ^ w7;

    assign w12  = w8  ^ g12;
    assign w13  = w12 ^ w9;
    assign w14  = w13 ^ w10;
    assign w15  = w14 ^ w11;

    assign w16  = w12 ^ g16;
    assign w17  = w16 ^ w13;
    assign w18  = w17 ^ w14;
    assign w19  = w18 ^ w15;

    assign w20  = w16 ^ g20;
    assign w21  = w20 ^ w17;
    assign w22  = w21 ^ w18;
    assign w23  = w22 ^ w19;

    assign w24  = w20 ^ g24;
    assign w25  = w24 ^ w21;
    assign w26  = w25 ^ w22;
    assign w27  = w26 ^ w23;

    assign w28  = w24 ^ g28;
    assign w29  = w28 ^ w25;
    assign w30  = w29 ^ w26;
    assign w31  = w30 ^ w27;

    assign w32  = w28 ^ g32;
    assign w33  = w32 ^ w29;
    assign w34  = w33 ^ w30;
    assign w35  = w34 ^ w31;

    assign w36  = w32 ^ g36;
    assign w37  = w36 ^ w33;
    assign w38  = w37 ^ w34;
    assign w39  = w38 ^ w35;

    assign w40  = w36 ^ g40;
    assign w41  = w40 ^ w37;
    assign w42  = w41 ^ w38;
    assign w43  = w42 ^ w39;

    // ---- Latch all 11 round keys on `load`, mux out by round_index ----
    reg [127:0] round_keys [0:10];
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i <= 10; i = i + 1)
                round_keys[i] <= 128'b0;
        end else if (load) begin
            round_keys[0]  <= {w0,  w1,  w2,  w3};
            round_keys[1]  <= {w4,  w5,  w6,  w7};
            round_keys[2]  <= {w8,  w9,  w10, w11};
            round_keys[3]  <= {w12, w13, w14, w15};
            round_keys[4]  <= {w16, w17, w18, w19};
            round_keys[5]  <= {w20, w21, w22, w23};
            round_keys[6]  <= {w24, w25, w26, w27};
            round_keys[7]  <= {w28, w29, w30, w31};
            round_keys[8]  <= {w32, w33, w34, w35};
            round_keys[9]  <= {w36, w37, w38, w39};
            round_keys[10] <= {w40, w41, w42, w43};
        end
    end

    assign round_key = round_keys[round_index];

endmodule
