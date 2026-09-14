// tb_inv_shift_rows.v
// Standalone unit test for shift_rows.v.
//
// Vector traced from the same FIPS-197 run: this is the state right after
// the initial AddRoundKey (see tb_add_round_key.v's expected output),
// fed through ShiftRows.

`timescale 1ns/1ps

module tb_inv_shift_rows;

    reg  [127:0] state_in;
    wire [127:0] state_out;

    inv_shift_rows dut (
        .state_in  (state_in),
        .state_out (state_out)
    );

    initial begin
        state_in = 128'h000102030405060708090a0b0c0d0e0f;
        #10;

        if (state_out === 128'h000d0a0704010e0b0805020f0c090603) begin
            $display("PASS: inv_shift_rows state_out = %h", state_out);
        end else begin
            $display("FAIL: inv_shift_rows state_out = %h, expected 000d0a0704010e0b0805020f0c090603", state_out);
        end

        $finish;
    end

endmodule
