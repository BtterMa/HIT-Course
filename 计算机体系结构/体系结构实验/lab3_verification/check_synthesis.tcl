set root [file normalize [file dirname [info script]]]
read_verilog [file join $root .. cpu_lab3 cache.v]
synth_design -top cache -part xc7a200tfbg676-2
report_utilization -file [file join $root results cache_utilization.rpt]
create_clock -period 10.000 [get_ports clk]
report_timing_summary -file [file join $root results cache_timing_synth.rpt]
write_checkpoint -force [file join $root results cache_synth.dcp]
puts "LAB3_SYNTHESIS_FINISHED"
