// tb_mix_columns.v
// Standalone unit test for mix_columns.v.
//
// Vector traced from the same FIPS-197 run: this is the real state after
// round 1's SubBytes + ShiftRows (not the same as the D4/BF/5D/30
// standalone teaching example we worked through by hand -- that example
// came from a different source and isn't part of this specific
// plaintext/key trace, so don't expect it to reappear here).
//
// This won't pass until all 16 output bytes (all 4 rows, all 4 columns)
// are implemented in mix_columns.v -- that's expected while you're still
// building it out row by row.

`timescale 1ns/1ps

module tb_mix_columns;

    reg  [127:0] state_in;
    wire [127:0] state_out;

    mix_columns dut (
        .state_in  (state_in),
        .state_out (state_out)
    );

    initial begin
        state_in = 128'h6353e08c0960e104cd70b751bacad0e7;
        #10;

        if (state_out === 128'h5f72641557f5bc92f7be3b291db9f91a) begin
            $display("PASS: mix_columns state_out = %h", state_out);
        end else begin
            $display("FAIL: mix_columns state_out = %h, expected 5f72641557f5bc92f7be3b291db9f91a", state_out);
        end

        $finish;
    end

endmodule
