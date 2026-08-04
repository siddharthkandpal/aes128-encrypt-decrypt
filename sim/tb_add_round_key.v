// tb_add_round_key.v
// Standalone unit test for add_round_key.v.
//
// Vector traced from the FIPS-197 test key/plaintext already used
// elsewhere in this project (see python_model/vectors.mem vector 0):
// this is literally the initial AddRoundKey step of round 0.

`timescale 1ns/1ps

module tb_add_round_key;

    reg  [127:0] state_in;
    reg  [127:0] round_key;
    wire [127:0] state_out;

    add_round_key dut (
        .state_in  (state_in),
        .round_key (round_key),
        .state_out (state_out)
    );

    initial begin
        state_in  = 128'h00112233445566778899aabbccddeeff;
        round_key = 128'h000102030405060708090a0b0c0d0e0f;
        #10;

        if (state_out === 128'h00102030405060708090a0b0c0d0e0f0) begin
            $display("PASS: add_round_key state_out = %h", state_out);
        end else begin
            $display("FAIL: add_round_key state_out = %h, expected 00102030405060708090a0b0c0d0e0f0", state_out);
        end

        $finish;
    end

endmodule
