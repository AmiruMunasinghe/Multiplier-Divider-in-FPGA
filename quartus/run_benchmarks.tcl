# ============================================================================
# Automated Quartus Prime Benchmark Script (EP4CE115F29C7)
# Compares Custom (Wallace / Goldschmidt / Matrix) vs Quartus built-in '*' & '/'
#
# Run from d:\dsd_ind\quartus in a Quartus shell or PowerShell with quartus_sh:
#   quartus_sh -t run_benchmarks.tcl
#
# Uses VIRTUAL_PIN ON on data buses so wide widths (32/64/128-bit) fit without
# exceeding package pin limits and report clean reg-to-reg Fmax & LE counts.
# ============================================================================
package require ::quartus::project
package require ::quartus::flow
package require ::quartus::report

# {rev_name  top_entity  params_list  dsp_mode  cycles}
set cases {
    {mult32_custom       bench_mult_wrapper   {N 32 CUSTOM 1}          OFF 1}
    {mult32_star_le      bench_mult_wrapper   {N 32 CUSTOM 0}          OFF 1}
    {mult32_star_dsp     bench_mult_wrapper   {N 32 CUSTOM 0}          ON  1}
    {div32_custom        bench_div_wrapper    {N 32 EXT 32 CUSTOM 1}   OFF 11}
    {div32_slash_le      bench_div_wrapper    {N 32 EXT 32 CUSTOM 0}   OFF 1}
    {mat3x3_8b_custom    bench_matrix_wrapper {M 3 N 8 CUSTOM 1}       OFF 1}
    {mat3x3_8b_star_le   bench_matrix_wrapper {M 3 N 8 CUSTOM 0}       OFF 1}
    {mat3x3_8b_star_dsp  bench_matrix_wrapper {M 3 N 8 CUSTOM 0}       ON  1}
}

set results {}

foreach c $cases {
    lassign $c rev top params dsp cycles
    puts "============================================================"
    puts "Compiling $rev ($top, DSP=$dsp, params=$params)..."
    puts "============================================================"

    project_new $rev -overwrite

    set_global_assignment -name FAMILY "Cyclone IV E"
    set_global_assignment -name DEVICE EP4CE115F29C7
    set_global_assignment -name TOP_LEVEL_ENTITY $top
    set_global_assignment -name NUM_PARALLEL_PROCESSORS ALL
    set_global_assignment -name SDC_FILE bench.sdc

    set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/wallace_mult.sv
    set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/goldschmidt_divider.sv
    set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/wallace_row_reduce.sv
    set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/brent_kung_adder.sv
    set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/matrix_mult.sv
    set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/baseline_ops.sv
    set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/bench_wrapper.sv

    set_global_assignment -name AUTO_DSP_RECOGNITION $dsp
    if {$dsp eq "OFF"} {
        set_global_assignment -name DSP_BLOCK_BALANCING "LOGIC ELEMENTS"
    }

    foreach {pname pval} $params {
        set_parameter -name $pname $pval
    }

    # Virtual pins on all data I/O so only clk uses a real pin
    set_instance_assignment -name VIRTUAL_PIN ON -to a
    set_instance_assignment -name VIRTUAL_PIN ON -to b
    set_instance_assignment -name VIRTUAL_PIN ON -to product
    set_instance_assignment -name VIRTUAL_PIN ON -to dividend
    set_instance_assignment -name VIRTUAL_PIN ON -to divisor
    set_instance_assignment -name VIRTUAL_PIN ON -to quotient
    set_instance_assignment -name VIRTUAL_PIN ON -to rst_n
    set_instance_assignment -name VIRTUAL_PIN ON -to start
    set_instance_assignment -name VIRTUAL_PIN ON -to busy
    set_instance_assignment -name VIRTUAL_PIN ON -to done
    set_instance_assignment -name VIRTUAL_PIN ON -to error
    set_instance_assignment -name VIRTUAL_PIN ON -to A
    set_instance_assignment -name VIRTUAL_PIN ON -to B
    set_instance_assignment -name VIRTUAL_PIN ON -to C

    if {[catch {execute_flow -compile} err]} {
        puts "ERROR compiling $rev: $err"
        lappend results [list $rev "ERR" "ERR" "ERR" "ERR" "ERR"]
        project_close
        continue
    }

    load_report
    set les  [get_fitter_resource_usage -le]
    set regs [get_fitter_resource_usage -reg]
    set dsps [get_fitter_resource_usage -resource "Embedded Multiplier 9-bit elements"]

    # Read Slow 1200mV 85C Fmax
    set fmax "N/A"
    set panel_name "Timing Analyzer||Slow 1200mV 85C Model||Slow 1200mV 85C Model Fmax Summary"
    set pid [get_report_panel_id $panel_name]
    if {$pid != -1} {
        set fmax_str [get_report_panel_data -id $pid -row 1 -col 0]
        regexp {([0-9]+\.[0-9]+)} $fmax_str -> fmax
    }

    if {$fmax ne "N/A" && $fmax > 0} {
        set lat [format "%.2f" [expr {$cycles * (1000.0 / $fmax)}]]
    } else {
        set lat "N/A"
    }

    lappend results [list $rev $les $regs $dsps $fmax $lat]
    unload_report
    project_close
}

puts "\n====================== BENCHMARK SUMMARY (EP4CE115F29C7) ======================"
puts [format "%-22s | %-12s | %-8s | %-6s | %-10s | %-12s" "Case" "Total LEs" "Regs" "DSP9" "Fmax(MHz)" "Latency(ns)"]
puts [string repeat "-" 82]
foreach r $results {
    lassign $r rev les regs dsps fmax lat
    puts [format "%-22s | %-12s | %-8s | %-6s | %-10s | %-12s" $rev $les $regs $dsps $fmax $lat]
}
