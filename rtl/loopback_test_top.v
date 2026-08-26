// loopback_test_top.v
// Throwaway hardware self-test: proves (or disproves) that the FPGA's own
// uart_tx/uart_rx and Pmod JD pins work correctly at real 100MHz, with the
// STM32 completely out of the picture.
//
// Wiring: jumper Pmod JD pin 1 (uart_tx) directly to Pmod JD pin 2
// (uart_rx), on the Arty board only -- no STM32 involved.
//
// Behavior: once out of reset, sends one fixed known byte (TEST_BYTE) out
// uart_tx exactly once. That byte loops straight back in over the jumper
// wire and gets received on uart_rx. led_done lights once the whole
// send/receive cycle has happened at all; led_pass lights only if the
// byte actually received back exactly matches TEST_BYTE.
//
// Port names deliberately match aes128_top.v's (clk, rst_n, uart_rx,
// uart_tx, led_done, led_pass) so the existing .xdc constraints work
// unchanged -- just point Top Module at this file instead.

module loopback_test_top (
    input  wire clk,
    input  wire rst_n,
    input  wire uart_rx,
    output wire uart_tx,
    output wire led_done,
    output wire led_pass
);

    localparam [7:0] TEST_BYTE = 8'hA5;

    wire [7:0] rx_byte;
    wire       rx_valid;
    wire       tx_busy;

    reg        sent;
    reg        tx_start;
    reg        done_reg;
    reg        pass_reg;

    uart_rx #(
        .CLK_FREQ_HZ (100_000_000),
        .BAUD_RATE   (115200)
    ) rx_inst (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx_line    (uart_rx),
        .data_out   (rx_byte),
        .data_valid (rx_valid)
    );

    uart_tx #(
        .CLK_FREQ_HZ (100_000_000),
        .BAUD_RATE   (115200)
    ) tx_inst (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (tx_start),
        .data_in  (TEST_BYTE),
        .tx_line  (uart_tx),
        .busy     (tx_busy)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sent     <= 1'b0;
            tx_start <= 1'b0;
            done_reg <= 1'b0;
            pass_reg <= 1'b0;
        end else begin
            tx_start <= 1'b0; // default: 1-cycle pulse, cleared unless set below

            // Send TEST_BYTE exactly once, the first cycle out of reset.
            if (!sent) begin
                tx_start <= 1'b1;
                sent     <= 1'b1;
            end

            // Latch the result the moment the loopback byte comes back.
            if (rx_valid) begin
                done_reg <= 1'b1;
                pass_reg <= (rx_byte == TEST_BYTE);
            end
        end
    end

    assign led_done = done_reg;
    assign led_pass = pass_reg;

endmodule
