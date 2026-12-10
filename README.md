# Parameterized Signed Multiplier, Divider & Matrix Multiplier on FPGA (Altera DE2-115)

Synthesizable SystemVerilog implementations of custom fixed-point/integer arithmetic architectures targeting **Intel Cyclone IV E (`EP4CE115F29C7` — Altera DE2-115)** without using DSP blocks or built-in `*`/`/` operators, along with self-checking testbenches, Quartus benchmark wrappers, and interactive DE2-115 PC-controlled demos via Quartus In-System Sources and Probes (ISSP).

---

## Architectures Implemented

### 1. 4-Stage Pipelined Signed Wallace Multiplier (`rtl/wallace_mult.sv`)
- **Compile-time width:** `N` (power of two, `N >= 8`: 8, 16, 32, 64, 128).
- **Algorithm:** Sign-extension trick for two's complement partial products → row-wise 3:2 Wallace carry-save reduction → Brent-Kung parallel-prefix final adder.
- **Pipelining:** 4 balanced stages (latency = **4 clock cycles**, throughput = 1 product/clock, `DSP = 0`).
  - Stage 1: Partial products + first half of Wallace CSA layers
  - Stage 2: Remaining Wallace CSA layers → 2 carry-save rows
  - Stage 3: Brent-Kung initial P/G + up-sweep
  - Stage 4: Brent-Kung down-sweep + final sum
- **Measured on EP4CE115 (N=32):** `Fmax = 250 MHz` (**16.0 ns** total latency).

### 2. Parameterized Signed Fixed-Point Divider (`rtl/goldschmidt_divider.sv`)
- **Compile-time width:** `N` integer bits, `EXT` fractional bits (default `N=32, EXT=32` → `Q32.32` two's complement fixed point).
- **Algorithm:** Goldschmidt iterative division (4 iterations) using Mitchell approximate multipliers with correction terms (following *arXiv:2508.14611*).
- **Latency:** Fixed **11 clock cycles** (`start` → `done`), divide-by-zero detection (`error` flag), ~99% accuracy (<1% relative error).
- **Measured on EP4CE115 (N=32, EXT=32):** `11,197 LEs` (10%), `0 DSPs`, `Fmax = 20 MHz` (**550 ns** total latency).

### 3. Parameterized Signed Matrix Multiplier (`rtl/matrix_mult.sv`)
- **Compile-time parameters:** Matrix size `M` (`3×3`, `5×5`, `7×7`, …) and element width `N` (`8`, `16`, …).
- **Datapath:** `M³` instances of `wallace_mult` → sign-extension to `2N + clog2(M)` bits → row-wise Wallace reduction (`rtl/wallace_row_reduce.sv`) → Brent-Kung adder (`rtl/brent_kung_adder.sv`) → output register (**5 clock cycles** total latency).

---

## Repository Structure

```text
rtl/
  wallace_mult.sv           # 4-stage pipelined signed Wallace + Brent-Kung multiplier
  goldschmidt_divider.sv    # 11-cycle signed fixed-point Goldschmidt + Mitchell divider
  matrix_mult.sv            # 5-stage pipelined M x M signed matrix multiplier
  wallace_row_reduce.sv     # Parameterized row-wise 3:2 Wallace compressor tree
  brent_kung_adder.sv       # Parameterized Brent-Kung parallel-prefix adder
  de2_115_demo.sv           # DE2-115 interactive demo (Mult + Div + 3x3 Matrix) via ISSP
  de2_115_matrix_issp.sv    # DE2-115 standalone 3x3 / 5x5 / 7x7 custom-input Matrix demo via ISSP
  baseline_ops.sv           # Quartus built-in '*' and '/' baselines
  bench_wrapper.sv          # Registered benchmark wrappers for TimeQuest Fmax/LE evaluation
  quartus_mult_cmp.sv       # Standalone c = a * b comparison module
  quartus_div_cmp.sv        # Standalone q = a / b comparison module
tb/
  tb_wallace_mult.sv        # Self-checking pipelined testbench for wallace_mult
  tb_goldschmidt_divider.sv # Self-checking testbench for goldschmidt_divider
  tb_matrix_mult.sv         # Self-checking pipelined testbench for matrix_mult
model/
  check_model.py            # Bit-accurate Python model for Wallace + Brent-Kung multiplier
  div_model.py              # Bit-accurate Python model for Goldschmidt + Mitchell divider
quartus/
  de2_115_demo.qsf          # DE2-115 pin assignments & project settings (EP4CE115F29C7)
  de2_115_demo.sdc          # 50 MHz on-board clock constraint
  bench.sdc                 # Clock constraint for synthesis benchmarking
  run_benchmarks.tcl        # Automated Quartus benchmark script
```

---

## Simulation (ModelSim / Questa)

```tcl
# 4-stage Wallace Multiplier (override width with -GN=8/16/32/64/128)
vlog -sv rtl/wallace_mult.sv tb/tb_wallace_mult.sv
vsim -c -GN=32 tb_wallace_mult -do "run -all; quit -f"

# Goldschmidt + Mitchell Divider (override with -GN=... -GEXT=...)
vlog -sv rtl/goldschmidt_divider.sv tb/tb_goldschmidt_divider.sv
vsim -c -GN=32 -GEXT=32 tb_goldschmidt_divider -do "run -all; quit -f"

# Matrix Multiplier (override with -GM=3/5/7 -GN=8)
vlog -sv rtl/wallace_mult.sv rtl/wallace_row_reduce.sv rtl/brent_kung_adder.sv rtl/matrix_mult.sv tb/tb_matrix_mult.sv
vsim -c -GM=3 -GN=8 tb_matrix_mult -do "run -all; quit -f"
```

---

## DE2-115 Hardware Demonstration (ISSP)

1. Compile `rtl/de2_115_demo.sv` (or `rtl/de2_115_matrix_issp.sv` for custom `3×3`/`5×5`/`7×7` matrix inputs) with the DE2-115 pin assignments in `quartus/de2_115_demo.qsf`.
2. Program the `.sof` via **Tools → Programmer** (`USB-Blaster`) and press `KEY[0]` to reset.
3. Open **Tools → In-System Sources and Probes Editor**, select the probe instances, and enable **Continuously Read Probe Data** to drive inputs from PC and view live results (`MULT`, `MLAT`, `DIVQ`, `DLAT`, `MATC`) on both PC and the DE2-115 `HEX7..HEX0` displays.
