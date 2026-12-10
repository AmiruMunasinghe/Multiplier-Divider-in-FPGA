## Quartus constraints for cyc4_pipelined_mult @ 100 MHz
create_clock -name clk -period 10.000 [get_ports clk]
derive_clock_uncertainty
# Async reset and data I/O are not the focus of the Fmax check
set_false_path -from [get_ports rst_n]
