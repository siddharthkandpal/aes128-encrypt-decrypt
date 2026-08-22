// tb_key_expansion.v
// Self-checking testbench for the pipelined key_expansion.v.
//
// Unlike the old fully-combinational version, round_key is no longer valid
// the instant after `load` -- expansion now takes 11 real clock cycles
// (1 to capture the cipher key, 10 to compute rounds 1-10). This bench
// waits on key_ready before checking anything, then verifies all 11 round
// keys for two different cipher keys back to back, to make sure a SECOND
// load correctly resets/re-expands rather than only working once.

module tb_key_expansion;

    reg clk;
    reg rst_n;
    reg load;
    reg [127:0] cipher_key;
    reg [3:0] round_index;
    wire [127:0] round_key;
    wire key_ready;

    reg [127:0] expected_round_keys [0:10];
    integer r;
    integer pass_count;
    integer total_count;

    key_expansion dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .load       (load),
        .cipher_key (cipher_key),
        .round_index(round_index),
        .round_key  (round_key),
        .key_ready  (key_ready)
    );

    always #5 clk = ~clk;

    task run_vector(input [127:0] key);
        begin
            @(negedge clk);
            cipher_key = key;
            load = 1;
            @(negedge clk) load = 0;

            // Real latency now -- wait for the FSM to actually finish
            // expanding instead of assuming it's instant.
            wait (key_ready == 1'b1);

            for (r = 0; r <= 10; r = r + 1) begin
                round_index = r[3:0];
                #1; // let the output mux settle
                total_count = total_count + 1;
                $display("Round %0d Key: %h", r, round_key);
                if (round_key !== expected_round_keys[r]) begin
                    $display("ERROR: Round %0d mismatch! Expected: %h, Got: %h",
                              r, expected_round_keys[r], round_key);
                end else begin
                    $display("PASS: Round %0d matches.", r);
                    pass_count = pass_count + 1;
                end
            end
        end
    endtask

    initial begin
        $dumpfile("tb_key_expansion.vcd");
        $dumpvars(0, tb_key_expansion);
    end

    initial begin
        clk        = 0;
        rst_n      = 0;
        load       = 0;
        cipher_key = 128'd0;
        round_index= 4'd0;
        pass_count = 0;
        total_count= 0;

        #20 rst_n = 1;

        // ------------------------------------------------------------
        // Vector 1: FIPS-197 Appendix A.1 example key.
        // ------------------------------------------------------------
        expected_round_keys[0]  = 128'h000102030405060708090a0b0c0d0e0f;
        expected_round_keys[1]  = 128'hd6aa74fdd2af72fadaa678f1d6ab76fe;
        expected_round_keys[2]  = 128'hb692cf0b643dbdf1be9bc5006830b3fe;
        expected_round_keys[3]  = 128'hb6ff744ed2c2c9bf6c590cbf0469bf41;
        expected_round_keys[4]  = 128'h47f7f7bc95353e03f96c32bcfd058dfd;
        expected_round_keys[5]  = 128'h3caaa3e8a99f9deb50f3af57adf622aa;
        expected_round_keys[6]  = 128'h5e390f7df7a69296a7553dc10aa31f6b;
        expected_round_keys[7]  = 128'h14f9701ae35fe28c440adf4d4ea9c026;
        expected_round_keys[8]  = 128'h47438735a41c65b9e016baf4aebf7ad2;
        expected_round_keys[9]  = 128'h549932d1f08557681093ed9cbe2c974e;
        expected_round_keys[10] = 128'h13111d7fe3944a17f307a78b4d2b30c5;
        run_vector(128'h000102030405060708090a0b0c0d0e0f);

        // ------------------------------------------------------------
        // Vector 2: a completely different key -- proves a SECOND load
        // correctly resets round_counter/curr_w* and re-expands, rather
        // than only ever working once.
        // ------------------------------------------------------------
        expected_round_keys[0]  = 128'h2b7e151628aed2a6abf7158809cf4f3c;
        expected_round_keys[1]  = 128'ha0fafe1788542cb123a339392a6c7605;
        expected_round_keys[2]  = 128'hf2c295f27a96b9435935807a7359f67f;
        expected_round_keys[3]  = 128'h3d80477d4716fe3e1e237e446d7a883b;
        expected_round_keys[4]  = 128'hef44a541a8525b7fb671253bdb0bad00;
        expected_round_keys[5]  = 128'hd4d1c6f87c839d87caf2b8bc11f915bc;
        expected_round_keys[6]  = 128'h6d88a37a110b3efddbf98641ca0093fd;
        expected_round_keys[7]  = 128'h4e54f70e5f5fc9f384a64fb24ea6dc4f;
        expected_round_keys[8]  = 128'head27321b58dbad2312bf5607f8d292f;
        expected_round_keys[9]  = 128'hac7766f319fadc2128d12941575c006e;
        expected_round_keys[10] = 128'hd014f9a8c9ee2589e13f0cc8b6630ca6;
        run_vector(128'h2b7e151628aed2a6abf7158809cf4f3c);

        $display("===================================");
        $display("%0d / %0d round keys passed", pass_count, total_count);
        $finish;
    end

endmodule
