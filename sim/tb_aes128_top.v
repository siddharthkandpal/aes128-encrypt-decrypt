// tb_aes128_top.v
// Integration testbench for aes128_top.v -- exercises the full path:
// "STM32" (a reference uart_tx) sends 32 bytes (16-byte key + 16-byte
// plaintext, MSB-first, no framing) into the DUT's uart_rx pin; the DUT's
// RX collector assembles both, auto-triggers aes128_core via
// collect_data_d2, the TX sequencer streams 16 ciphertext bytes back out;
// a reference uart_rx ("host") decodes those and the result is compared
// against 5 known-answer AES-128 vectors.
//
// Uses REAL hardware timing (100 MHz clock, 115200 baud) rather than the
// scaled-down values in tb_uart_tx.v/tb_uart_rx.v -- this is the first
// bench meant to look like the actual Arty A7 <-> STM32 link, not just a
// fast per-module check.

module tb_aes128_top;

    localparam CLK_FREQ_HZ = 100_000_000; // Arty A7's real onboard clock
    localparam BAUD_RATE   = 115200;      // real STM32 <-> FPGA link speed

    reg clk;
    reg rst_n;
    reg mode; // added mode for carrying encrypt/decrypt info for the aescore.

    // ------------------------------------------------------------------
    // "STM32" reference driver -- reuses the already-verified uart_tx to
    // source the 32-byte key+plaintext payload onto the DUT's uart_rx pin,
    // same loopback-driver technique as tb_uart_rx.v.
    // ------------------------------------------------------------------
    reg        stm_start;
    reg  [7:0] stm_data;
    wire       stm_busy;
    wire       stm_line;

    uart_tx #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE)
    ) stm32_ref (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (stm_start),
        .data_in  (stm_data),
        .tx_line  (stm_line),
        .busy     (stm_busy)
    );

    // ------------------------------------------------------------------
    // DUT
    // ------------------------------------------------------------------
    wire dut_tx_line;
    wire led_done, led_pass;

    aes128_top dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .uart_rx   (stm_line),
        .uart_tx   (dut_tx_line),
        .mode      (mode),
        .led_done  (led_done),
        .led_pass  (led_pass)
    );

    // ------------------------------------------------------------------
    // "Host PC" reference receiver -- decodes the DUT's uart_tx output the
    // same way a real downstream receiver would, so this only checks the
    // documented wire protocol, not any DUT-internal timing.
    // ------------------------------------------------------------------
    wire [7:0] host_data;
    wire       host_valid;

    uart_rx #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE)
    ) host_rx (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx_line    (dut_tx_line),
        .data_out   (host_data),
        .data_valid (host_valid)
    );

    always #5 clk = ~clk; // 10ns period -> 100 MHz

    // ------------------------------------------------------------------
    // 5 known-answer vectors. #0 is the FIPS-197 Appendix B/C.1 example
    // (same one aes128_core's own testbench uses). #1-#4 are the four ECB
    // blocks from NIST SP800-38A Appendix F.1.1, all sharing one key.
    // ------------------------------------------------------------------
    reg [127:0] keys       [0:4];
    reg [127:0] plaintexts [0:4];
    reg [127:0] expected   [0:4];

    integer v, b;
    reg [127:0] result;
    integer pass_count;
    integer total_count;

    // Sends one byte out over the "STM32" reference driver and waits for
    // it to fully clear the line before returning -- same pattern as
    // tb_uart_rx.v's stimulus loop.
    task send_byte(input [7:0] data);
        begin
            @(negedge clk);
            stm_data  = data;
            stm_start = 1'b1;
            @(negedge clk) stm_start = 1'b0;
            wait (stm_busy == 1'b0);
        end
    endtask

    // One full round trip over the real UART link: set the direction pin,
    // stream 32 bytes in (key then payload, MSB-first, unframed), then
    // collect the 16 bytes the TX sequencer streams back.
    //
    // `mode` is set before the first byte goes out, so it's stable for the
    // ~278,000 clocks the transfer takes -- which matters, since
    // aes128_core reads `decrypt` live rather than latching it.
    task run_transaction (input         direction,
                          input [127:0] k,
                          input [127:0] payload,
                          output [127:0] out_block);
        begin
            mode = direction;
            @(negedge clk);

            for (b = 15; b >= 0; b = b - 1)
                send_byte(k[8*b +: 8]);
            for (b = 15; b >= 0; b = b - 1)
                send_byte(payload[8*b +: 8]);

            // Rebuild the 128-bit result by shifting each arriving byte in
            // at the bottom -- matches the TX sequencer's MSB-first order.
            out_block = 128'd0;
            for (b = 0; b < 16; b = b + 1) begin
                wait (host_valid == 1'b1);
                out_block = {out_block[119:0], host_data};
                // host_valid stays high for a full clock PERIOD, so without
                // waiting for it to fall the next iteration would re-capture
                // the same byte.
                wait (host_valid == 1'b0);
            end

            #200; // let everything settle before the next transaction
        end
    endtask

    task check (input [127:0] got, input [127:0] want, input [120:0] label);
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
        $dumpfile("tb_aes128_top.vcd");
        $dumpvars(0, tb_aes128_top);
    end

    initial begin
        keys[0]       = 128'h000102030405060708090a0b0c0d0e0f;
        plaintexts[0] = 128'h00112233445566778899aabbccddeeff;
        expected[0]   = 128'h69c4e0d86a7b0430d8cdb78070b4c55a;

        keys[1]       = 128'h2b7e151628aed2a6abf7158809cf4f3c;
        plaintexts[1] = 128'h6bc1bee22e409f96e93d7e117393172a;
        expected[1]   = 128'h3ad77bb40d7a3660a89ecaf32466ef97;

        keys[2]       = 128'h2b7e151628aed2a6abf7158809cf4f3c;
        plaintexts[2] = 128'hae2d8a571e03ac9c9eb76fac45af8e51;
        expected[2]   = 128'hf5d3d58503b9699de785895a96fdbaaf;

        keys[3]       = 128'h2b7e151628aed2a6abf7158809cf4f3c;
        plaintexts[3] = 128'h30c81c46a35ce411e5fbc1191a0a52ef;
        expected[3]   = 128'h43b1cd7f598ece23881b00e3ed030688;

        keys[4]       = 128'h2b7e151628aed2a6abf7158809cf4f3c;
        plaintexts[4] = 128'hf69f2445df4f9b17ad2b417be66c3710;
        expected[4]   = 128'h7b0c785e27e8ad3f8223207104725dd4;

        clk         = 0;
        rst_n       = 0;
        mode        = 1'b0;
        stm_start   = 0;
        stm_data    = 8'h00;
        pass_count  = 0;
        total_count = 0;

        #20 rst_n = 1;
        @(negedge clk);

        // ---------------- ENCRYPT ----------------
        // mode = 0. Send key + plaintext, expect the published ciphertext.
        $display("========== ENCRYPT (mode = 0) ==========");
        for (v = 0; v < 5; v = v + 1) begin
            $display("--- Vector %0d ---", v);
            $display("  key        : %h", keys[v]);
            $display("  plaintext  : %h", plaintexts[v]);
            run_transaction(1'b0, keys[v], plaintexts[v], result);
            check(result, expected[v], "encrypt");
        end

        // ---------------- DECRYPT ----------------
        // mode = 1. Send key + CIPHERTEXT, expect the original plaintext.
        // Same vectors, payload and expectation swapped -- this is the only
        // bench that exercises decrypt through the real UART path (RX
        // collector, core, TX sequencer), rather than at the core's ports.
        $display("========== DECRYPT (mode = 1) ==========");
        for (v = 0; v < 5; v = v + 1) begin
            $display("--- Vector %0d ---", v);
            $display("  key        : %h", keys[v]);
            $display("  ciphertext : %h", expected[v]);
            run_transaction(1'b1, keys[v], expected[v], result);
            check(result, plaintexts[v], "decrypt");
        end

        $display("===================================");
        $display("%0d / %0d checks passed", pass_count, total_count);
        $finish;
    end

endmodule
