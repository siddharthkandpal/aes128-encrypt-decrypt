// shift_rows.v
// Forward ShiftRows: cyclically left-shifts row r of the 4x4 state matrix
// by r bytes (row 0 unshifted, row 1 by 1, row 2 by 2, row 3 by 3).
// Purely combinational rewiring — no arithmetic.
// Reference: FIPS-197, Section 5.1.2.

module shift_rows (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);




//Shift Rows: row 0:  shifts 0 positions cyclically
//row 1: 1 position shift cyclically
//row 2: 2 position shifts cyclically
//row 3: 3 position shifts cyclically
//declaring wires for reorg output


wire [7:0] b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15; //slicing 128 bit data into chunks of 8 for matrix reroute

//Byte slicing 128 bit , 128/8 = 16, b0-b15.

assign b0 = state_in[127:120];
assign b1 = state_in[119:112];
assign b2 = state_in[111:104];
assign b3 = state_in[103:96];
assign b4 = state_in[95:88]; 
assign b5 = state_in[87:80];
assign b6 = state_in[79:72];
assign b7 = state_in[71:64];
assign b8 = state_in[63:56];
assign b9 = state_in[55:48];
assign b10 = state_in[47:40];
assign b11 = state_in[39:32];
assign b12 = state_in[31:24];
assign b13 = state_in[23:16];
assign b14 = state_in[15:8];
assign b15 = state_in[7:0];




// Named outputs per row/column, following the same shift pattern we
// derived by hand: row r shifted left by r positions.
// row 0 (r=0): unchanged
// row 1 (r=1): (b1,b5,b9,b13)  -> (b5,b9,b13,b1)
// row 2 (r=2): (b2,b6,b10,b14) -> (b10,b14,b2,b6)
// row 3 (r=3): (b3,b7,b11,b15) -> (b15,b3,b7,b11)

wire [7:0] o_r0_c0, o_r0_c1, o_r0_c2, o_r0_c3;
wire [7:0] o_r1_c0, o_r1_c1, o_r1_c2, o_r1_c3;
wire [7:0] o_r2_c0, o_r2_c1, o_r2_c2, o_r2_c3;
wire [7:0] o_r3_c0, o_r3_c1, o_r3_c2, o_r3_c3;

// row 0: no shift
assign o_r0_c0 = b0;
assign o_r0_c1 = b4;
assign o_r0_c2 = b8;
assign o_r0_c3 = b12;

// row 1: shift left 1
assign o_r1_c0 = b5;
assign o_r1_c1 = b9;
assign o_r1_c2 = b13;
assign o_r1_c3 = b1;

// row 2: shift left 2
assign o_r2_c0 = b10;
assign o_r2_c1 = b14;
assign o_r2_c2 = b2;
assign o_r2_c3 = b6;

// row 3: shift left 3
assign o_r3_c0 = b15;
assign o_r3_c1 = b3;
assign o_r3_c2 = b7;
assign o_r3_c3 = b11;

// Reassemble state_out in the same byte order/convention as state_in was
// sliced (byte0 = MSB ... byte15 = LSB), reading column-major:
// byte0=row0col0, byte1=row1col0, byte2=row2col0, byte3=row3col0,
// byte4=row0col1, ... byte15=row3col3.
assign state_out = {o_r0_c0, o_r1_c0, o_r2_c0, o_r3_c0,
                     o_r0_c1, o_r1_c1, o_r2_c1, o_r3_c1,
                     o_r0_c2, o_r1_c2, o_r2_c2, o_r3_c2,
                     o_r0_c3, o_r1_c3, o_r2_c3, o_r3_c3};


endmodule
