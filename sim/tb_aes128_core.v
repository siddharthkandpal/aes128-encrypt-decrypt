// tb_aes128_core.v
// End-to-end testbench for aes128_core: drives multiple independently
// verified AES-128-ECB known-answer test vectors through the full encrypt
// datapath (LOAD -> INIT_ROUND -> ROUNDS -> FINAL_ROUND -> DONE) and
// checks each resulting ciphertext.
//
// Vectors (each cross-checked with `openssl enc -aes-128-ecb`, not just
// transcribed from memory):
//   0: FIPS-197 Appendix B
//   1: NIST SP 800-38A F.1.1 (ECB-AES128.Encrypt, block 1)
//   2: all-zero key and plaintext

module tb_aes128_core;

    reg          clk;
    reg          rst_n;
    reg          start;
    reg          decrypt;
    reg  [127:0] key_in;
    reg  [127:0] data_in;
    wire [127:0] data_out;
    wire         done;

    aes128_core dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (start),
        .decrypt  (decrypt),
        .key_in   (key_in),
        .data_in  (data_in),
        .data_out (data_out),
        .done     (done)
    );

    reg [127:0] keys       [0:2];
    reg [127:0] plaintexts [0:2];
    reg [127:0] expected   [0:2];
    integer i;
    integer pass_count;

    // Dump every signal in this testbench (including everything inside the
    // dut hierarchy, since $dumpvars(0, ...) is recursive) to a VCD file
    // for viewing in GTKWave: `gtkwave tb_aes128_core.vcd`.
    initial begin
        $dumpfile("tb_aes128_core.vcd");
        $dumpvars(0, tb_aes128_core);
    end

    initial begin
        keys[0]       = 128'h000102030405060708090a0b0c0d0e0f;
        plaintexts[0] = 128'h00112233445566778899aabbccddeeff;
        expected[0]   = 128'h69c4e0d86a7b0430d8cdb78070b4c55a;

        keys[1]       = 128'h2b7e151628aed2a6abf7158809cf4f3c;
        plaintexts[1] = 128'h6bc1bee22e409f96e93d7e117393172a;
        expected[1]   = 128'h3ad77bb40d7a3660a89ecaf32466ef97;

        keys[2]       = 128'h00000000000000000000000000000000;
        plaintexts[2] = 128'h00000000000000000000000000000000;
        expected[2]   = 128'h66e94bd4ef8a2c3b884cfa59ca342b2e;

        clk        = 0;
        rst_n      = 0;
        start      = 0;
        decrypt    = 0;
        key_in     = 128'b0;
        data_in    = 128'b0;
        pass_count = 0;

        #5 rst_n = 1;

        for (i = 0; i <= 2; i = i + 1) begin
            @(negedge clk);
            key_in  = keys[i];
            data_in = plaintexts[i];
            start   = 1;
            @(negedge clk) start = 0;

            wait (done == 1'b1);
            #1; // let data_out settle combinationally after done goes high

            $display("--- Vector %0d ---", i);
            $display("Key      : %h", keys[i]);
            $display("Plaintext: %h", plaintexts[i]);
            $display("Got CT   : %h", data_out);
            $display("Expected : %h", expected[i]);

            if (data_out === expected[i]) begin
                $display("PASS");
                pass_count = pass_count + 1;
            end else begin
                $display("FAIL");
            end

            // Let the FSM return to IDLE before starting the next vector.
            @(negedge clk);
        end

        $display("===================================");
        $display("%0d / 3 vectors passed", pass_count);
        $finish;
    end

    always #5 clk = ~clk;

endmodule
