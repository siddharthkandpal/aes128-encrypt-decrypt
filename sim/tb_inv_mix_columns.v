// tb_inv_mix_columns.v
// Self-checking round-trip test for inv_mix_columns.v: chains the already-
// verified mix_columns.v forward transform into inv_mix_columns.v and
// checks that the original state comes back out. No externally-derived
// expected values needed -- if the two modules are genuine inverses of
// each other, this holds for ANY input, so a wiring/GF(2^8) math bug in
// either module shows up as a mismatch here.

module tb_inv_mix_columns;

    reg  [127:0] state_in;
    wire [127:0] mixed;
    wire [127:0] unmixed;

    integer pass_count;
    integer total_count;

    mix_columns     mc_inst  (.state_in (state_in), .state_out (mixed));
    inv_mix_columns imc_inst (.state_in (mixed),     .state_out (unmixed));

    task check_vector(input [127:0] vec);
        begin
            state_in = vec;
            #1; // combinational settle through both chained modules
            total_count = total_count + 1;
            if (unmixed === state_in) begin
                pass_count = pass_count + 1;
                $display("PASS: state_in=%h -> mixed=%h -> unmixed=%h", state_in, mixed, unmixed);
            end else begin
                $display("FAIL: state_in=%h -> mixed=%h -> unmixed=%h (expected unmixed == state_in)",
                          state_in, mixed, unmixed);
            end
        end
    endtask

    initial begin
        pass_count  = 0;
        total_count = 0;

        check_vector(128'h000102030405060708090a0b0c0d0e0f); // all distinct bytes
        check_vector(128'h00112233445566778899aabbccddeeff); // FIPS-197 App. B plaintext
        check_vector(128'hffffffffffffffffffffffffffffffff); // all-ones
        check_vector(128'h00000000000000000000000000000000); // all-zero
        check_vector(128'h6bc1bee22e409f96e93d7e117393172a); // NIST SP800-38A block 1

        $display("===================================");
        $display("%0d / %0d vectors passed", pass_count, total_count);
        $finish;
    end

endmodule
