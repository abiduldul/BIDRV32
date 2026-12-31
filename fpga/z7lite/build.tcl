# vivado -mode batch -source build.tcl -tclargs <folder repo>   
set repo [lindex $argv 0]
set_param general.maxThreads 2
read_verilog -sv [concat [glob $repo/rtl/*.sv] $repo/fpga/z7lite/z7lite_top.sv]
read_xdc $repo/fpga/z7lite/z7lite.xdc
synth_design -top z7lite_top -part xc7z020clg400-1

opt_design; 
place_design; 
phys_opt_design; 

route_design
report_timing_summary -file timing_summary.rpt
report_utilization -file util.rpt
report_drc -file drc.rpt

set wns [get_property SLACK [get_timing_paths -setup -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -hold -max_paths 1]]
puts "HASIL papan 50 MHz: wns=$wns whs=$whs"

if {$wns < 0 || $whs < 0} { 
    puts "GAGAL: timing tidak terpenuhi, bitstream tidak dibuat"; 
    exit 1 
}

write_bitstream -force z7lite.bit
puts "LOLOS: z7lite.bit"
