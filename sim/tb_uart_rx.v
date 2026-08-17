// tb_uart_rx.v
// Self-checking testbench for uart_rx.v.
//
// Instead of hand-crafting bit-level waveforms to drive rx_line, this uses
// the already-verified uart_tx as a reference driver: its tx_line output
// is wired straight into uart_rx's rx_line input. Since uart_tx passed its
// own 5/5-vector testbench already, any framing bug it introduces here
// would be a regression, not a fresh unknown -- so this test is purely
// checking uart_rx's own correctness (and, as a side effect, that the two
// modules genuinely agree on the wire format).
//
// Same reduced CLK_FREQ_HZ/BAUD_RATE override as tb_uart_tx.v, for the same
// reason: keeps DIVISOR/TICKS_PER_BIT small so simulation and waveforms
// stay fast and readable.

module tb_uart_rx;

    // CLK_FREQ_HZ must be at least BAUD_RATE*16 for TICKS_PER_BIT (in
    // uart_rx) to come out >= 1 -- 1_000_000/100_000 alone would be fine
    // for uart_tx's plain DIVISOR, but truncates to 0 once uart_rx divides
    // by 16 again for oversampling. 1_600_000 gives TICKS_PER_BIT exactly 1
    // (fastest possible sim) and uart_tx's own DIVISOR a clean 16.
    localparam CLK_FREQ_HZ = 1_600_000;
    localparam BAUD_RATE   = 100_000;

    reg        clk;
    reg        rst_n;

    // Drive side (known-good reference)
    reg        tx_start;
    reg  [7:0] tx_data_in;
    wire       tx_busy;
    wire       serial_line;

    uart_tx #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE)
    ) tx_ref (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (tx_start),
        .data_in  (tx_data_in),
        .tx_line  (serial_line),
        .busy     (tx_busy)
    );

    // DUT
    wire [7:0] rx_data_out;
    wire       rx_data_valid;

    uart_rx #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE)
    ) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx_line    (serial_line),
        .data_out   (rx_data_out),
        .data_valid (rx_data_valid)
    );

    always #5 clk = ~clk;

    reg [7:0] test_bytes [0:4];
    integer   i;
    integer   pass_count;

    initial begin
        $dumpfile("tb_uart_rx.vcd");
        $dumpvars(0, tb_uart_rx);
    end

    initial begin
        test_bytes[0] = 8'h00;
        test_bytes[1] = 8'hFF;
        test_bytes[2] = 8'h55;
        test_bytes[3] = 8'hAA;
        test_bytes[4] = 8'h3C;

        clk        = 0;
        rst_n      = 0;
        tx_start   = 0;
        tx_data_in = 8'h00;
        pass_count = 0;

        #20 rst_n = 1;

        for (i = 0; i <= 4; i = i + 1) begin
            @(negedge clk);
            tx_data_in = test_bytes[i];
            tx_start   = 1;
            @(negedge clk) tx_start = 0;

            // Wait for the DUT to signal a completed byte, rather than
            // guessing at timing -- data_valid is exactly what a real
            // downstream consumer (the frame-level sequencer) would wait on.
            wait (rx_data_valid == 1'b1);

            $display("--- Vector %0d ---", i);
            $display("Sent     : %h", test_bytes[i]);
            $display("Received : %h", rx_data_out);

            if (rx_data_out === test_bytes[i]) begin
                $display("PASS");
                pass_count = pass_count + 1;
            end else begin
                $display("FAIL");
            end

            // Let both DUT and reference driver return to IDLE before the
            // next vector.
            wait (tx_busy == 1'b0);
            @(negedge clk);
        end

        $display("===================================");
        $display("%0d / 5 vectors passed", pass_count);
        $finish;
    end

endmodule
