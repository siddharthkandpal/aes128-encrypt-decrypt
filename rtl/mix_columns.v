// mix_columns.v
// Forward MixColumns: each column of the state is treated as a
// polynomial over GF(2^8) and multiplied by the fixed polynomial
// {03}x^3 + {01}x^2 + {01}x + {02} (mod x^4 + 1).
//
// Instantiate gf_mult.v (or dedicated mult2/mult3) four times per column,
// four columns per state — 16 byte outputs total.
//
// Reference: FIPS-197, Section 5.1.3.

module mix_columns (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);

//shift columns take in a column and multiply by a fix 4x4 matrix

//4x4 matrix =
//[2 3 1 1]
//[1 2 3 1]
//[1 1 2 3]
//[3 1 1 2]

//C X R:
//[b0] * [2 3 1 1] = *o_col0_s0
//[b1]   [1 2 3 1] = o_col0_s1
//[b2]   [1 1 2 3] = o_col0_s2 
//[b3]   [3 1 1 2] = o_col0_s3

// Same byte-slicing convention as shift_rows.v: byte0 = MSB ... byte15 = LSB
wire [7:0] b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15;

assign b0  = state_in[127:120];
assign b1  = state_in[119:112];
assign b2  = state_in[111:104];
assign b3  = state_in[103:96];
assign b4  = state_in[95:88];
assign b5  = state_in[87:80];
assign b6  = state_in[79:72];
assign b7  = state_in[71:64];
assign b8  = state_in[63:56];
assign b9  = state_in[55:48];
assign b10 = state_in[47:40];
assign b11 = state_in[39:32];
assign b12 = state_in[31:24];
assign b13 = state_in[23:16];
assign b14 = state_in[15:8];
assign b15 = state_in[7:0];

// Group into the 4 columns the matrix operates on. Matches the row/col
// convention from shift_rows.v: column c = bytes {4c, 4c+1, 4c+2, 4c+3}.
// col{N}_s0..s3 correspond to s0,s1,s2,s3 in the row-0..row-3 formulas
// we worked through by hand (col{N}_s0 = top row, col{N}_s3 = bottom row).

wire [7:0] col0_s0, col0_s1, col0_s2, col0_s3;
wire [7:0] col1_s0, col1_s1, col1_s2, col1_s3;
wire [7:0] col2_s0, col2_s1, col2_s2, col2_s3;
wire [7:0] col3_s0, col3_s1, col3_s2, col3_s3;

assign col0_s0 = b0;  assign col0_s1 = b1;  assign col0_s2 = b2;  assign col0_s3 = b3;
assign col1_s0 = b4;  assign col1_s1 = b5;  assign col1_s2 = b6;  assign col1_s3 = b7;
assign col2_s0 = b8;  assign col2_s1 = b9;  assign col2_s2 = b10; assign col2_s3 = b11;
assign col3_s0 = b12; assign col3_s1 = b13; assign col3_s2 = b14; assign col3_s3 = b15;

// TODO: for each column, compute the 4 output bytes using the matrix
// (2x + 3x + 1x + 1x per row, per the worked D4/BF example), then
// reassemble state_out in the same byte order convention as above.

//col0 elements get multiplied bu the row elements 2,3,1,1

wire [7:0] o_col0_s0, o_col0_s1, o_col0_s2, o_col0_s3;
wire [7:0] o_col1_s0, o_col1_s1, o_col1_s2, o_col1_s3;
wire [7:0] o_col2_s0, o_col2_s1, o_col2_s2, o_col2_s3;
wire [7:0] o_col3_s0, o_col3_s1, o_col3_s2, o_col3_s3;

// TODO: assign each o_col{N}_s{R} using the matrix row R applied to
// col{N}_s0..s3 (GF(2^8) multiply-and-XOR, per row [2,3,1,1] / [1,2,3,1] /
// [1,1,2,3] / [3,1,1,2]), then reassemble state_out from all 16 o_col*
// wires using the same byte-order convention as b0..b15 above.


//NEW B0:
//Mul*2 XOR MUL*3 XOR c0s2 XOR c0s3
wire [7:0] mul_b0_col0_s0;
assign mul_b0_col0_s0 = col0_s0[7] ? ({col0_s0[6:0],1'b0} ^ 8'h1B) : {col0_s0[6:0],1'b0} ;

//Mul*3, we check for bit 7 element to be a 1 then xor with original col0_s1 element.
wire[7:0] mul_b0_col0_s1, temp_b0_col0_s1;
assign temp_b0_col0_s1 = col0_s1[7] ? ({col0_s1[6:0],1'b0} ^ 8'h1B) : {col0_s1[6:0],1'b0} ;
assign mul_b0_col0_s1 = temp_b0_col0_s1 ^ col0_s1;

//Mul*1 elements get passed the same
assign o_col0_s0 = mul_b0_col0_s0 ^ mul_b0_col0_s1 ^ col0_s2 ^ col0_s3; // new b0 = Row1 of 4x4  matrix * column

//NEW B1:
//C X R:
//[b0] * [2 3 1 1] = o_col0_s0
//[b1]   [1 2 3 1] = *o_col0_s1
//[b2]   [1 1 2 3] = o_col0_s2 
//[b3]   [3 1 1 2] = o_col0_s3


//c0s0 XOR MUL*2*c0s1 XOR Mul*3*c0s2 XOR c0s3
//Mul*1 stays the same, Mul* 2
wire [7:0] mul_b1_col0_s1;
assign mul_b1_col0_s1 = col0_s1[7] ? ({col0_s1[6:0],1'b0} ^ 8'h1B) : {col0_s1[6:0],1'b0} ;

//Mul*3 
wire [7:0] mul_b1_col0_s2, temp_b1_col0_s2;
assign temp_b1_col0_s2 = col0_s2[7] ? ({col0_s2[6:0],1'b0} ^ 8'h1B) : {col0_s2[6:0],1'b0} ;
assign mul_b1_col0_s2  = temp_b1_col0_s2 ^ col0_s2;

//col0_s3 stays the same
assign o_col0_s1 = col0_s0 ^ mul_b1_col0_s1 ^ mul_b1_col0_s2 ^ col0_s3;

//NEW B2:
//C X R:
//[b0] * [2 3 1 1] = o_col0_s0
//[b1]   [1 2 3 1] = o_col0_s1
//[b2]   [1 1 2 3] = *o_col0_s2 
//[b3]   [3 1 1 2] = o_col0_s3
//c0s0 XOR c0s1 XOR Mul*2*c0s2 XOR MUL*3*c0s3

wire [7:0] mul_b2_col0_s2;
assign mul_b2_col0_s2 = col0_s2[7] ? ({col0_s2[6:0],1'b0} ^ 8'h1B) : {col0_s2[6:0],1'b0} ;

wire [7:0] mul_b2_col0_s3, temp_b2_col0_s3;
assign temp_b2_col0_s3 = col0_s3[7] ? ({col0_s3[6:0],1'b0} ^ 8'h1B) : {col0_s3[6:0],1'b0} ;
assign mul_b2_col0_s3 = temp_b2_col0_s3 ^ col0_s3;

assign o_col0_s2 = col0_s0 ^ col0_s1 ^ mul_b2_col0_s2 ^ mul_b2_col0_s3;

// ---- col0 row3 (o_col0_s3): 3,1,1,2 ----
wire [7:0] temp_b3_col0_s0, mul_b3_col0_s0;
assign temp_b3_col0_s0 = col0_s0[7] ? ({col0_s0[6:0],1'b0} ^ 8'h1B) : {col0_s0[6:0],1'b0};
assign mul_b3_col0_s0 = temp_b3_col0_s0 ^ col0_s0;
wire [7:0] mul_b3_col0_s3;
assign mul_b3_col0_s3 = col0_s3[7] ? ({col0_s3[6:0],1'b0} ^ 8'h1B) : {col0_s3[6:0],1'b0};
assign o_col0_s3 = mul_b3_col0_s0 ^ col0_s1 ^ col0_s2 ^ mul_b3_col0_s3;

// ==== col1 ====
// col1 row0 (o_col1_s0): (2, 3, 1, 1)
wire [7:0] mul_b0_col1_s0;
assign mul_b0_col1_s0 = col1_s0[7] ? ({col1_s0[6:0],1'b0} ^ 8'h1B) : {col1_s0[6:0],1'b0};
wire [7:0] temp_b0_col1_s1, mul_b0_col1_s1;
assign temp_b0_col1_s1 = col1_s1[7] ? ({col1_s1[6:0],1'b0} ^ 8'h1B) : {col1_s1[6:0],1'b0};
assign mul_b0_col1_s1 = temp_b0_col1_s1 ^ col1_s1;
assign o_col1_s0 = mul_b0_col1_s0 ^ mul_b0_col1_s1 ^ col1_s2 ^ col1_s3;

// col1 row1 (o_col1_s1): (1, 2, 3, 1)
wire [7:0] mul_b1_col1_s1;
assign mul_b1_col1_s1 = col1_s1[7] ? ({col1_s1[6:0],1'b0} ^ 8'h1B) : {col1_s1[6:0],1'b0};
wire [7:0] temp_b1_col1_s2, mul_b1_col1_s2;
assign temp_b1_col1_s2 = col1_s2[7] ? ({col1_s2[6:0],1'b0} ^ 8'h1B) : {col1_s2[6:0],1'b0};
assign mul_b1_col1_s2 = temp_b1_col1_s2 ^ col1_s2;
assign o_col1_s1 = col1_s0 ^ mul_b1_col1_s1 ^ mul_b1_col1_s2 ^ col1_s3;

// col1 row2 (o_col1_s2): (1, 1, 2, 3)
wire [7:0] mul_b2_col1_s2;
assign mul_b2_col1_s2 = col1_s2[7] ? ({col1_s2[6:0],1'b0} ^ 8'h1B) : {col1_s2[6:0],1'b0};
wire [7:0] temp_b2_col1_s3, mul_b2_col1_s3;
assign temp_b2_col1_s3 = col1_s3[7] ? ({col1_s3[6:0],1'b0} ^ 8'h1B) : {col1_s3[6:0],1'b0};
assign mul_b2_col1_s3 = temp_b2_col1_s3 ^ col1_s3;
assign o_col1_s2 = col1_s0 ^ col1_s1 ^ mul_b2_col1_s2 ^ mul_b2_col1_s3;

// col1 row3 (o_col1_s3): (3, 1, 1, 2)
wire [7:0] temp_b3_col1_s0, mul_b3_col1_s0;
assign temp_b3_col1_s0 = col1_s0[7] ? ({col1_s0[6:0],1'b0} ^ 8'h1B) : {col1_s0[6:0],1'b0};
assign mul_b3_col1_s0 = temp_b3_col1_s0 ^ col1_s0;
wire [7:0] mul_b3_col1_s3;
assign mul_b3_col1_s3 = col1_s3[7] ? ({col1_s3[6:0],1'b0} ^ 8'h1B) : {col1_s3[6:0],1'b0};
assign o_col1_s3 = mul_b3_col1_s0 ^ col1_s1 ^ col1_s2 ^ mul_b3_col1_s3;

// ==== col2 ====
// col2 row0 (o_col2_s0): (2, 3, 1, 1)
wire [7:0] mul_b0_col2_s0;
assign mul_b0_col2_s0 = col2_s0[7] ? ({col2_s0[6:0],1'b0} ^ 8'h1B) : {col2_s0[6:0],1'b0};
wire [7:0] temp_b0_col2_s1, mul_b0_col2_s1;
assign temp_b0_col2_s1 = col2_s1[7] ? ({col2_s1[6:0],1'b0} ^ 8'h1B) : {col2_s1[6:0],1'b0};
assign mul_b0_col2_s1 = temp_b0_col2_s1 ^ col2_s1;
assign o_col2_s0 = mul_b0_col2_s0 ^ mul_b0_col2_s1 ^ col2_s2 ^ col2_s3;

// col2 row1 (o_col2_s1): (1, 2, 3, 1)
wire [7:0] mul_b1_col2_s1;
assign mul_b1_col2_s1 = col2_s1[7] ? ({col2_s1[6:0],1'b0} ^ 8'h1B) : {col2_s1[6:0],1'b0};
wire [7:0] temp_b1_col2_s2, mul_b1_col2_s2;
assign temp_b1_col2_s2 = col2_s2[7] ? ({col2_s2[6:0],1'b0} ^ 8'h1B) : {col2_s2[6:0],1'b0};
assign mul_b1_col2_s2 = temp_b1_col2_s2 ^ col2_s2;
assign o_col2_s1 = col2_s0 ^ mul_b1_col2_s1 ^ mul_b1_col2_s2 ^ col2_s3;

// col2 row2 (o_col2_s2): (1, 1, 2, 3)
wire [7:0] mul_b2_col2_s2;
assign mul_b2_col2_s2 = col2_s2[7] ? ({col2_s2[6:0],1'b0} ^ 8'h1B) : {col2_s2[6:0],1'b0};
wire [7:0] temp_b2_col2_s3, mul_b2_col2_s3;
assign temp_b2_col2_s3 = col2_s3[7] ? ({col2_s3[6:0],1'b0} ^ 8'h1B) : {col2_s3[6:0],1'b0};
assign mul_b2_col2_s3 = temp_b2_col2_s3 ^ col2_s3;
assign o_col2_s2 = col2_s0 ^ col2_s1 ^ mul_b2_col2_s2 ^ mul_b2_col2_s3;

// col2 row3 (o_col2_s3): (3, 1, 1, 2)
wire [7:0] temp_b3_col2_s0, mul_b3_col2_s0;
assign temp_b3_col2_s0 = col2_s0[7] ? ({col2_s0[6:0],1'b0} ^ 8'h1B) : {col2_s0[6:0],1'b0};
assign mul_b3_col2_s0 = temp_b3_col2_s0 ^ col2_s0;
wire [7:0] mul_b3_col2_s3;
assign mul_b3_col2_s3 = col2_s3[7] ? ({col2_s3[6:0],1'b0} ^ 8'h1B) : {col2_s3[6:0],1'b0};
assign o_col2_s3 = mul_b3_col2_s0 ^ col2_s1 ^ col2_s2 ^ mul_b3_col2_s3;

// ==== col3 ====
// col3 row0 (o_col3_s0): (2, 3, 1, 1)
wire [7:0] mul_b0_col3_s0;
assign mul_b0_col3_s0 = col3_s0[7] ? ({col3_s0[6:0],1'b0} ^ 8'h1B) : {col3_s0[6:0],1'b0};
wire [7:0] temp_b0_col3_s1, mul_b0_col3_s1;
assign temp_b0_col3_s1 = col3_s1[7] ? ({col3_s1[6:0],1'b0} ^ 8'h1B) : {col3_s1[6:0],1'b0};
assign mul_b0_col3_s1 = temp_b0_col3_s1 ^ col3_s1;
assign o_col3_s0 = mul_b0_col3_s0 ^ mul_b0_col3_s1 ^ col3_s2 ^ col3_s3;

// col3 row1 (o_col3_s1): (1, 2, 3, 1)
wire [7:0] mul_b1_col3_s1;
assign mul_b1_col3_s1 = col3_s1[7] ? ({col3_s1[6:0],1'b0} ^ 8'h1B) : {col3_s1[6:0],1'b0};
wire [7:0] temp_b1_col3_s2, mul_b1_col3_s2;
assign temp_b1_col3_s2 = col3_s2[7] ? ({col3_s2[6:0],1'b0} ^ 8'h1B) : {col3_s2[6:0],1'b0};
assign mul_b1_col3_s2 = temp_b1_col3_s2 ^ col3_s2;
assign o_col3_s1 = col3_s0 ^ mul_b1_col3_s1 ^ mul_b1_col3_s2 ^ col3_s3;

// col3 row2 (o_col3_s2): (1, 1, 2, 3)
wire [7:0] mul_b2_col3_s2;
assign mul_b2_col3_s2 = col3_s2[7] ? ({col3_s2[6:0],1'b0} ^ 8'h1B) : {col3_s2[6:0],1'b0};
wire [7:0] temp_b2_col3_s3, mul_b2_col3_s3;
assign temp_b2_col3_s3 = col3_s3[7] ? ({col3_s3[6:0],1'b0} ^ 8'h1B) : {col3_s3[6:0],1'b0};
assign mul_b2_col3_s3 = temp_b2_col3_s3 ^ col3_s3;
assign o_col3_s2 = col3_s0 ^ col3_s1 ^ mul_b2_col3_s2 ^ mul_b2_col3_s3;

// col3 row3 (o_col3_s3): (3, 1, 1, 2)
wire [7:0] temp_b3_col3_s0, mul_b3_col3_s0;
assign temp_b3_col3_s0 = col3_s0[7] ? ({col3_s0[6:0],1'b0} ^ 8'h1B) : {col3_s0[6:0],1'b0};
assign mul_b3_col3_s0 = temp_b3_col3_s0 ^ col3_s0;
wire [7:0] mul_b3_col3_s3;
assign mul_b3_col3_s3 = col3_s3[7] ? ({col3_s3[6:0],1'b0} ^ 8'h1B) : {col3_s3[6:0],1'b0};
assign o_col3_s3 = mul_b3_col3_s0 ^ col3_s1 ^ col3_s2 ^ mul_b3_col3_s3;

assign state_out = {o_col0_s0, o_col0_s1, o_col0_s2, o_col0_s3,
                     o_col1_s0, o_col1_s1, o_col1_s2, o_col1_s3,
                     o_col2_s0, o_col2_s1, o_col2_s2, o_col2_s3,
                     o_col3_s0, o_col3_s1, o_col3_s2, o_col3_s3};

endmodule
