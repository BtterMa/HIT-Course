set root [file normalize [file dirname [info script]]]
set cpu_dir [file normalize [file join $root .. cpu_lab2]]
create_project -in_memory -part xc7a200tfbg676-2
read_verilog [glob [file join $cpu_dir *.v]]
set_property include_dirs [list $cpu_dir] [current_fileset]
synth_design -top cpu -part xc7a200tfbg676-2
create_clock -period 20.000 -name cpu_clk [get_ports clk]
report_utilization -file [file join $root results utilization.rpt]
report_timing_summary -file [file join $root results timing_synthesis.rpt]
report_drc -file [file join $root results drc_synthesis.rpt]
write_checkpoint -force [file join $root results cpu_synth.dcp]
puts "CPU_SYNTHESIS_PASSED"
