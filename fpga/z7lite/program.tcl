# vivado -mode batch -source program.tcl -tclargs <z7lite.bit>   
open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices xc7z020*] 0]
set_property PROGRAM.FILE [lindex $argv 0] $dev
program_hw_devices $dev
puts "SELESAI: lihat PL_LED1 (lulus) dan PL_LED2"
