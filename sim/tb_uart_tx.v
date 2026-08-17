// tb_uart_tx.v
// Self-checking testbench for uart_tx.v.
//
// Approach: rather than pre-computing exact absolute times based on the
// DUT's internal register latency (fragile -- couples the test to
// implementation details that could shift if the FSM is restructured),
// this anchors on the real falling edge of tx_line (the start bit) and
// then samples purely by counting DIVISOR-length bit periods from there.
// That's a black-box, protocol-level check: it only assumes the documented
// UART framing (start bit low, 8 data bits LSB-first, stop bit high, each
// exactly one bit period long) rather than any DUT-internal timing detail.
//
// CLK_FREQ_HZ/BAUD_RATE are overridden to small values purely to keep
// DIVISOR (and therefore simulated run time / waveform size) small --
// the FSM logic under test doesn't care what the real DIVISOR is.

module tb_uart_tx;

    localparam CLK_FREQ_HZ = 1_000_000;
    localparam BAUD_RATE   = 100_000;
    localparam DIVISOR     = CLK_FREQ_HZ / BAUD_RATE; // 10 clk cycles/bit

    reg        clk;
    reg        rst_n;
    reg        start;
    reg  [7:0] data_in;
    wire       tx_line;
    wire       busy;

    uart_tx #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE)
    ) dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .start   (start),
        .data_in (data_in),
        .tx_line (tx_line),
        .busy    (busy)
    );

    always #5 clk = ~clk;

    // Known-answer bytes chosen for real coverage, not just "does it run":
    // all-zero and all-one data bits specifically test that the FSM counts
    // bit periods correctly even when tx_line never toggles mid-byte (the
    // start-bit falling edge is the only guaranteed transition to anchor
    // on); 0x55/0xAA are the two alternating-bit patterns, catching a
    // reversed bit order immediately since they're each other's mirror.
    reg [7:0] test_bytes [0:4];
    integer   i, bit_i;
    reg [7:0] captured;
    integer   pass_count;

    initial begin
        $dumpfile("tb_uart_tx.vcd");
        $dumpvars(0, tb_uart_tx);
    end

    initial begin
        test_bytes[0] = 8'h00;
        test_bytes[1] = 8'hFF;
        test_bytes[2] = 8'h55;
        test_bytes[3] = 8'hAA;
        test_bytes[4] = 8'h3C;

        clk        = 0;
        rst_n      = 0;
        start      = 0;
        data_in    = 8'h00;
        pass_count = 0;

        #20 rst_n = 1;

        for (i = 0; i <= 4; i = i + 1) begin
            @(negedge clk);
            data_in = test_bytes[i];
            start   = 1;
            @(negedge clk) start = 0;

            // Anchor on the real start-bit edge instead of assuming exact
            // internal latency.
            @(negedge tx_line);

            // Sample the start bit at its mid-point.
            repeat (DIVISOR/2) @(posedge clk);
            if (tx_line !== 1'b0)
                $display("Vector %0d: FAIL -- start bit not low", i);

            // Sample each of the 8 data bits, LSB-first, one full bit
            // period apart from the start-bit sample point.
            captured = 8'h00;
            for (bit_i = 0; bit_i < 8; bit_i = bit_i + 1) begin
                repeat (DIVISOR) @(posedge clk);
                captured[bit_i] = tx_line;
            end

            // Sample the stop bit, one more bit period later.
            repeat (DIVISOR) @(posedge clk);
            if (tx_line !== 1'b1)
                $display("Vector %0d: FAIL -- stop bit not high", i);

            $display("--- Vector %0d ---", i);
            $display("Sent     : %h", test_bytes[i]);
            $display("Captured : %h", captured);

            if (captured === test_bytes[i]) begin
                $display("PASS");
                pass_count = pass_count + 1;
            end else begin
                $display("FAIL");
            end

            // Let the FSM return to IDLE before the next vector.
            wait (busy == 1'b0);
            @(negedge clk);
        end

        $display("===================================");
        $display("%0d / 5 vectors passed", pass_count);
        $finish;
    end

endmodule
