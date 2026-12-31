# vivado -mode batch -source timing.tcl -tclargs <folder repo> <part> <periode awal ns>
# Place and route out-of-context. Periode dinaikkan 0,5 ns sampai setup dan hold terpenuhi,
# jadi Fmax yang dilaporkan berasal dari hasil yang benar-benar lolos timing.
lassign $argv repo part period
set_param general.maxThreads 2
read_verilog -sv [concat [glob $repo/rtl/*.sv] $repo/fpga/timing_top.sv]
synth_design -top timing_top -part $part -mode out_of_context
create_clock -name clk -period $period [get_ports clk]
opt_design
write_checkpoint -force opt.dcp

for {set i 1} {$i <= 10} {incr i} {
    if {$i > 1} { close_design; open_checkpoint opt.dcp }
    create_clock -name clk -period $period [get_ports clk]
    place_design; phys_opt_design; route_design
    set wns [get_property SLACK [get_timing_paths -setup -max_paths 1]]
    set whs [get_property SLACK [get_timing_paths -hold -max_paths 1]]
    puts "HASIL part=$part periode=$period wns=$wns whs=$whs"
    if {$wns >= 0 && $whs >= 0} {
        report_utilization -hierarchical -file util_hier.rpt
        report_utilization -file util.rpt
        report_timing -max_paths 1 -file timing.rpt
        report_timing_summary -file timing_summary.rpt
        report_power -file power.rpt
        puts "LOLOS part=$part periode_ns=$period fmax_mhz=[format %.1f [expr {1000.0 / $period}]]"
        exit 0
    }
    set period [expr {$period + 0.5}]
}
puts "GAGAL: tidak ada periode yang lolos"
exit 1
