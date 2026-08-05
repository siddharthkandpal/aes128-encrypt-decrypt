//TB for key expansion module and testing it

module tb_key_expansion;

    reg clk;
    reg rst_n;
    reg load;
    reg [127:0] cipher_key;
    reg [3:0] round_index;
    wire [127:0] round_key;
    reg [127:0] expected_round_keys [0:10];


    key_expansion dut (
        .clk(clk),
        .rst_n(rst_n),
        .load(load),
        .cipher_key(cipher_key),
        .round_index(round_index),
        .round_key(round_key)
    );


    initial begin
        // Initialize signals
        clk = 0;
        rst_n = 0;
        load = 0;
        cipher_key = 128'h000102030405060708090a0b0c0d0e0f; // Example cipher key
        round_index = 4'd0;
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


        // Apply reset
        #5 rst_n = 1;

        // Load the cipher key
        @(negedge clk) load = 1;

        // Test round keys for all rounds (0 to 10)
        for (round_index = 4'd0; round_index <= 4'd10; round_index = round_index + 1) begin
            #10; // Wait for the round key to be generated
            $display("Round %d Key: %h", round_index, round_key);
            if (round_key !== expected_round_keys[round_index]) begin
                $display("ERROR: Round %d Key mismatch! Expected: %h, Got: %h", round_index, expected_round_keys[round_index], round_key);
            end else begin
                $display("PASS: Round %d Key matches expected value.", round_index);
            end
        end

        $finish;
    end

    // Clock generation
    always #5 clk = ~clk;

endmodule
