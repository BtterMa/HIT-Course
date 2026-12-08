# Run: vivado -mode batch -source create_project.tcl
set root [file normalize [file dirname [info script]]]
set cpu_dir [file normalize [file join $root .. cpu_lab2]]
create_project lab2_sim [file join $root vivado] -part xc7a200tfbg676-2 -force
add_files [glob [file join $cpu_dir *.v]]
add_files [file join $cpu_dir cpu.h]
set_property include_dirs [list $cpu_dir] [get_filesets sources_1]
set_property top cpu [get_filesets sources_1]
add_files -fileset sim_1 [file join $root tb_lab2.sv]
set_property include_dirs [list $cpu_dir $root] [get_filesets sim_1]
set_property top tb_lab2 [get_filesets sim_1]
set_property -dict [list xsim.elaborate.xelab.more_options {-timescale 1ns/1ps}] [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
# Testbench uses relative data/result paths in the simulator run directory.
# Stage the memory files in Vivado 2019.2's standard simulator run directory.
set sim_dir [file join $root vivado lab2_sim.sim sim_1 behav xsim]
file mkdir $sim_dir
file mkdir [file join $sim_dir data]
foreach asset [glob [file join $root data *]] {
    file copy -force $asset [file join $sim_dir data [file tail $asset]]
}
file mkdir [file join $sim_dir results]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
close_project
