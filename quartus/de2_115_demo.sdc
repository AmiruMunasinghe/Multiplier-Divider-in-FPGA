## Timing constraints for DE2-115 interactive demo (50 MHz on-board oscillator)
create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]
derive_clock_uncertainty

# Push buttons, LEDs, and 7-seg displays are asynchronous human I/O
set_false_path -from [get_ports {KEY[*]}]
set_false_path -to   [get_ports {LEDR[*] LEDG[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*] HEX6[*] HEX7[*]}]
