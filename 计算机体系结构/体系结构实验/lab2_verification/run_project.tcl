set root [file normalize [file dirname [info script]]]
open_project [file join $root vivado lab2_sim.xpr]
set sim_dir [file join $root vivado lab2_sim.sim sim_1 behav xsim]
file mkdir $sim_dir
file mkdir [file join $sim_dir data]
foreach asset [glob [file join $root data *]] {
    file copy -force $asset [file join $sim_dir data [file tail $asset]]
}
file mkdir [file join $sim_dir results]
launch_simulation -simset sim_1 -mode behavioral
close_sim
set fh [open [file join $root vivado lab2_sim.sim sim_1 behav xsim simulate.log] r]
set log [read $fh]; close $fh
close_project
if {[string first "ALL TESTS PASSED" $log] < 0} {error "GUI project simulation failed"}
puts "GUI_PROJECT_SIMULATION_FINISHED"
