## aes128_top.xdc
## Project-specific pin constraints for aes128_top.v on the Arty A7-35T.
## Derived from Arty-A7-35-Master.xdc (kept in this same folder) -- only
## the 5 pins aes128_top.v actually uses are uncommented here, renamed to
## match its port names. For future projects on this board, go back to
## the master file and repeat: uncomment what you need, rename the port.

## Clock signal (100 MHz onboard oscillator, pin E3, MRCC input)
set_property -dict { PACKAGE_PIN E3    IOSTANDARD LVCMOS33 } [get_ports { clk }]; #IO_L12P_T1_MRCC_35 Sch=gclk[100]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { clk }];

## Reset button (CK_RST, idles high, low when pressed -- active-low rst_n)
set_property -dict { PACKAGE_PIN C2    IOSTANDARD LVCMOS33 } [get_ports { rst_n }]; #IO_L16P_T2_35 Sch=ck_rst

## Push button 0 (BTN0, momentary, idles low, high while held)
set_property -dict { PACKAGE_PIN D9    IOSTANDARD LVCMOS33 } [get_ports { btn_start }]; #IO_L6N_T0_VREF_16 Sch=btn[0]

## LEDs: LD4 = done, LD5 = pass/fail
set_property -dict { PACKAGE_PIN H5    IOSTANDARD LVCMOS33 } [get_ports { led_done }]; #IO_L24N_T3_35 Sch=led[4]
set_property -dict { PACKAGE_PIN J5    IOSTANDARD LVCMOS33 } [get_ports { led_pass }]; #IO_25_35 Sch=led[5]

## UART TX pin (Pmod JA pin 1, idles high, low during start bit, etc.)
set_property -dict { PACKAGE_PIN D4    IOSTANDARD LVCMOS33 } [get_ports { uart_tx }]; #IO_L11N_T1_SRCC_35 Sch=jd[1]
set_property -dict { PACKAGE_PIN D3    IOSTANDARD LVCMOS33 } [get_ports { uart_rx }]; #IO_L12N_T1_MRCC_35 Sch=jd[2]    

## Encrypt/Decrypt mode for aes128 top to be decided by Sw0.
set_property -dict { PACKAGE_PIN A8    IOSTANDARD LVCMOS33 } [get_ports { mode }]; #IO_L12N_T1_MRCC_16 Sch=sw[0]
