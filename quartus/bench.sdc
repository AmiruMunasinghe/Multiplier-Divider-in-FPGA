## Timing constraints for registered benchmark wrappers
## Target: 50 MHz (20 ns period). TimeQuest reports exact Fmax and critical path delay
## regardless of target period; Latency (ns) = Cycles * (1000 / Fmax_MHz).
create_clock -name clk -period 20.000 [get_ports clk]
derive_clock_uncertainty
