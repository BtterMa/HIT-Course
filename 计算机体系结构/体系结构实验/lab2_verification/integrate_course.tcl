# Add the CPU to the supplied project and regenerate stale memory-IP products.
# Test programs, expected answers, checker RTL and constraints are not edited.
set root [file normalize [file dirname [info script]]]
set workspace [file normalize [file join $root ..]]
set project [file join $workspace fu_env coa lab2 lab2.xpr]
if {![file exists ${project}.before_cpu_lab2.bak]} {
    file copy $project ${project}.before_cpu_lab2.bak
}
open_project $project
set cpu_dir [file join $workspace cpu_lab2]
add_files -norecurse [glob [file join $cpu_dir *.v]]
add_files -norecurse [file join $cpu_dir cpu.h]
set_property include_dirs [list $cpu_dir] [get_filesets sources_1]
set_property top soc_top [get_filesets sources_1]
set_property top tb [get_filesets sim_1]
set mem_ips [get_ips -filter {NAME =~ cpu_inst* || NAME =~ cpu_ans* || NAME == cpu_data_ram}]
reset_target all $mem_ips
generate_target all $mem_ips
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
close_project
puts "COURSE_PROJECT_INTEGRATED"
