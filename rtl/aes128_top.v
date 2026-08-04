// aes128_top.v
// Arty A7 board wrapper around aes128_core.v.
//
// Design decision: how does the outside world load key/plaintext and read
// back ciphertext? Two reasonable options for a resume project:
//   (a) UART command interface (send key+data bytes serially, read result
//       back over the same link) — lets you script tests from the Python
//       golden model directly against real hardware. More work, better demo.
//   (b) Switches + buttons + 7-segment/LEDs for a manual demo — fast to
//       bring up, but painful for loading 256 bits of key+plaintext by hand.
// Recommendation: start with (b) to confirm the core works on real silicon,
// then add (a) once the core is verified, since (a) is the piece worth
// showing off.
//
// Board pin mapping goes in a separate .xdc constraints file, not here.

module aes128_top (
    input  wire clk,      // Arty A7 100 MHz onboard oscillator, used directly
                           // (no MMCM/clocking wizard — decided the round
                           // datapath has plenty of timing slack at 100 MHz)
    input  wire rst_n,

    // TODO: replace with your chosen interface (UART or switches/buttons).
    input  wire         start,
    input  wire         decrypt,
    input  wire [127:0] key_in,
    input  wire [127:0] data_in,
    output wire [127:0] data_out,
    output wire         done,
    output wire         led_done     // drive an onboard LED with `done`
);

    // TODO: instantiate aes128_core and wire up the chosen I/O interface.

endmodule
