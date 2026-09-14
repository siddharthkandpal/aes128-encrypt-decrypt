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

    // xtime: multiply-by-2 in GF(2^8). Shift left by 1; if a 1 fell off
    // the top (original bit 7 was set), XOR with 0x1B to reduce back into
    // the field per AES's modulus x^8+x^4+x^3+x+1.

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


    function [7:0] mul2;
        input [7:0] byte_in;
        begin
            if (byte_in[7] == 1'b0) begin
                mul2 = byte_in << 1;
            end else begin
                mul2 = (byte_in << 1) ^ 8'h1b;
            end
        end
    endfunction

    // mul4 = mul2 chained twice -- multiply-by-4, i.e. x^2.
    function [7:0] mul4;
        input [7:0] byte_in;
        begin
            mul4 = mul2(mul2(byte_in));
        end
    endfunction

    // mul8 = mul2 chained three times -- multiply-by-8, i.e. x^3.
    function [7:0] mul8;
        input [7:0] byte_in;
        begin
            mul8 = mul2(mul2(mul2(byte_in)));
        end
    endfunction

    // mul9 = mul8 + 1 -- multiply-by-9, i.e. x^3 + 1.
    function [7:0] mul9;
        input [7:0] byte_in;
        begin
            mul9 = mul8(byte_in) ^ byte_in;
        end
    endfunction

    // mul11 = mul8 + mul2 + 1 -- multiply-by-11, i.e. x^3 + x + 1.
    function [7:0] mul11;
        input [7:0] byte_in;
        begin
            mul11 = mul8(byte_in) ^ mul2(byte_in) ^ byte_in;
        end
    endfunction

    // mul13 = mul8 + mul4 + 1 -- multiply-by-13, i.e. x^3 + x^2 + 1.
    function [7:0] mul13;
        input [7:0] byte_in;
        begin
            mul13 = mul8(byte_in) ^ mul4(byte_in) ^ byte_in;
        end
    endfunction

    // mul14 = mul8 + mul4 + mul2 -- multiply-by-14, i.e. x^3 + x^2 + x.
    function [7:0] mul14;
        input [7:0] byte_in;
        begin
            mul14 = mul8(byte_in) ^ mul4(byte_in) ^ mul2(byte_in);
        end
    endfunction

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


//Nice, now I can create the inverse mix columns matrix multiplication using the above functions. The inverse mix columns matrix is as follows:
// | 0e 0b 0d 09 |
// | 09 0e 0b 0d |
// | 0d 09 0e 0b |
// | 0b 0d 09 0e |

// [b0 b1 b2 b3] * [0e 0b 0d 09] = [b0*0e + b1*0b + b2*0d + b3*09]
// b0 = o_col0_s0 = mul14(col0_s0) ^ mul11(col0_s1) ^ mul13(col0_s2) ^ mul9(col0_s3);
assign o_col0_s0 = mul14(col0_s0) ^ mul11(col0_s1) ^ mul13(col0_s2) ^ mul9(col0_s3);
//b1 = o_col0_s1 = mul9(col0_s0) ^ mul14(col0_s1) ^ mul11(col0_s2) ^ mul13(col0_s3);
assign o_col0_s1 = mul9(col0_s0) ^ mul14(col0_s1) ^ mul11(col0_s2) ^ mul13(col0_s3);
//b2 = o_col0_s2 = mul13(col0_s0) ^ mul9(col0_s1) ^ mul14(col0_s2) ^ mul11(col0_s3);
assign o_col0_s2 = mul13(col0_s0) ^ mul9(col0_s1) ^ mul14(col0_s2) ^ mul11(col0_s3);
//b3 = o_col0_s3 = mul11(col0_s0) ^ mul13(col0_s1) ^ mul9(col0_s2) ^ mul14(col0_s3);
assign o_col0_s3 = mul11(col0_s0) ^ mul13(col0_s1) ^ mul9(col0_s2) ^ mul14(col0_s3);

// [b4 b5 b6 b7] * [0e 0b 0d 09] = [b4*0e + b5*0b + b6*0d + b7*09]
// b4 = o_col1_s0 = mul14(col1_s0) ^ mul11(col1_s1) ^ mul13(col1_s2) ^ mul9(col1_s3);
assign o_col1_s0 = mul14(col1_s0) ^ mul11(col1_s1) ^ mul13(col1_s2) ^ mul9(col1_s3);
// b5 = o_col1_s1 = mul9(col1_s0) ^ mul14(col1_s1) ^ mul11(col1_s2) ^ mul13(col1_s3);
assign o_col1_s1 = mul9(col1_s0) ^ mul14(col1_s1) ^ mul11(col1_s2) ^ mul13(col1_s3);
// b6 = o_col1_s2 = mul13(col1_s0) ^ mul9(col1_s1) ^ mul14(col1_s2) ^ mul11(col1_s3);
assign o_col1_s2 = mul13(col1_s0) ^ mul9(col1_s1) ^ mul14(col1_s2) ^ mul11(col1_s3);
// b7 = o_col1_s3 = mul11(col1_s0) ^ mul13(col1_s1) ^ mul9(col1_s2) ^ mul14(col1_s3);
assign o_col1_s3 = mul11(col1_s0) ^ mul13(col1_s1) ^ mul9(col1_s2) ^ mul14(col1_s3);   

// [b8 b9 b10 b11] * [0e 0b 0d 09] = [b8*0e + b9*0b + b10*0d + b11*09]
// b8 = o_col2_s0 = mul14(col2_s0) ^ mul11(col2_s1) ^ mul13(col2_s2) ^ mul9(col2_s3);
assign o_col2_s0 = mul14(col2_s0) ^ mul11(col2_s1) ^ mul13(col2_s2) ^ mul9(col2_s3);
// b9 = o_col2_s1 = mul9(col2_s0) ^ mul14(col2_s1) ^ mul11(col2_s2) ^ mul13(col2_s3);
assign o_col2_s1 = mul9(col2_s0) ^ mul14(col2_s1) ^ mul11(col2_s2) ^ mul13(col2_s3);
// b10 = o_col2_s2 = mul13(col2_s0) ^ mul9(col2_s1) ^ mul14(col2_s2) ^ mul11(col2_s3);
assign o_col2_s2 = mul13(col2_s0) ^ mul9(col2_s1) ^ mul14(col2_s2) ^ mul11(col2_s3);
// b11 = o_col2_s3 = mul11(col2_s0) ^ mul13(col2_s1) ^ mul9(col2_s2) ^ mul14(col2_s3);
assign o_col2_s3 = mul11(col2_s0) ^ mul13(col2_s1) ^ mul9(col2_s2) ^ mul14(col2_s3);

// [b12 b13 b14 b15] * [0e 0b 0d 09] = [b12*0e + b13*0b + b14*0d + b15*09]
// b12 = o_col3_s0 = mul14(col3_s0) ^ mul11(col3_s1) ^ mul13(col3_s2) ^ mul9(col3_s3);
assign o_col3_s0 = mul14(col3_s0) ^ mul11(col3_s1) ^ mul13(col3_s2) ^ mul9(col3_s3);
// b13 = o_col3_s1 = mul9(col3_s0) ^ mul14(col3_s1) ^ mul11(col3_s2) ^ mul13(col3_s3);
assign o_col3_s1 = mul9(col3_s0) ^ mul14(col3_s1) ^ mul11(col3_s2) ^ mul13(col3_s3);
// b14 = o_col3_s2 = mul13(col3_s0) ^ mul9(col3_s1) ^ mul14(col3_s2) ^ mul11(col3_s3);
assign o_col3_s2 = mul13(col3_s0) ^ mul9(col3_s1) ^ mul14(col3_s2) ^ mul11(col3_s3);
// b15 = o_col3_s3 = mul11(col3_s0) ^ mul13(col3_s1) ^ mul9(col3_s2) ^ mul14(col3_s3);
assign o_col3_s3 = mul11(col3_s0) ^ mul13(col3_s1) ^ mul9(col3_s2) ^ mul14(col3_s3);    

assign state_out = {o_col0_s0, o_col0_s1, o_col0_s2, o_col0_s3,
                     o_col1_s0, o_col1_s1, o_col1_s2, o_col1_s3,
                     o_col2_s0, o_col2_s1, o_col2_s2, o_col2_s3,
                     o_col3_s0, o_col3_s1, o_col3_s2, o_col3_s3};
endmodule
