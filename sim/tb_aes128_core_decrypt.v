// tb_aes128_core_decrypt.v
// Exercises the decrypt path of aes128_core two independent ways per vector:
//
//   1. Known-answer decrypt: feed the published ciphertext with decrypt=1 and
//      check the recovered plaintext matches the published plaintext.
//   2. Round trip: encrypt the plaintext with this same core, then feed that
//      ciphertext straight back in with decrypt=1 and check we land on the
//      original plaintext.
//
// (1) catches a decrypt path that is self-consistent but wrong (e.g. both
// directions sharing an identical bug). (2) catches direction-specific bugs
// without depending on any externally-transcribed value. Running both means a
// single failing check tells you which kind of bug you have.

module tb_aes128_core_decrypt;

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

    reg [127:0] ct;   // ciphertext produced by this core
    reg [127:0] pt;   // plaintext recovered by this core
    integer i;
    integer pass_count;
    integer total_count;

    always #5 clk = ~clk;

    initial begin
        $dumpfile("tb_aes128_core_decrypt.vcd");
        $dumpvars(0, tb_aes128_core_decrypt);
    end

    // Drive one full operation and hand back whatever the core produced.
    // Waits for done to fall again before returning, so back-to-back calls
    // can't re-trigger on the same done pulse.
    task run_op (input mode, input [127:0] k, input [127:0] din, output [127:0] dout);
        begin
            @(negedge clk);
            decrypt = mode;
            key_in  = k;
            data_in = din;
            start   = 1'b1;
            @(negedge clk) start = 1'b0;

            wait (done == 1'b1);
            #1;
            dout = data_out;

            wait (done == 1'b0);
            @(negedge clk);
        end
    endtask

    task check (input [127:0] got, input [127:0] want, input [200:0] label);
        begin
            total_count = total_count + 1;
            if (got === want) begin
                pass_count = pass_count + 1;
                $display("  PASS  %0s  %h", label, got);
            end else begin
                $display("  FAIL  %0s  got %h  expected %h", label, got, want);
            end
        end
    endtask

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

        clk         = 0;
        rst_n       = 0;
        start       = 0;
        decrypt     = 0;
        key_in      = 128'b0;
        data_in     = 128'b0;
        pass_count  = 0;
        total_count = 0;

        #20 rst_n = 1;
        @(negedge clk);

        for (i = 0; i <= 2; i = i + 1) begin
            $display("--- Vector %0d ---", i);
            $display("  key       : %h", keys[i]);
            $display("  plaintext : %h", plaintexts[i]);

            // Encrypt (regression check -- the decrypt wiring must not have
            // broken the already-working forward path).
            run_op(1'b0, keys[i], plaintexts[i], ct);
            check(ct, expected[i], "encrypt      ");

            // Known-answer decrypt: published ciphertext -> published plaintext.
            run_op(1'b1, keys[i], expected[i], pt);
            check(pt, plaintexts[i], "decrypt (KAT)");

            // Round trip: our own ciphertext -> back to the original plaintext.
            run_op(1'b1, keys[i], ct, pt);
            check(pt, plaintexts[i], "round trip   ");
        end

        $display("===================================");
        $display("%0d / %0d checks passed", pass_count, total_count);
        $finish;
    end

endmodule
