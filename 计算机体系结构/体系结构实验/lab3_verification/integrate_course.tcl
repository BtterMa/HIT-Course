set root [file normalize [file dirname [info script]]]
set workspace [file normalize [file join $root ..]]
set project [file join $workspace fu_env coa lab3 lab3.xpr]
if {![file exists ${project}.before_cpu_lab3.bak]} {
    file copy $project ${project}.before_cpu_lab3.bak
}
open_project $project
add_files -norecurse [file join $workspace cpu_lab3 cache.v]
set_property top soc_top [get_filesets sources_1]
set_property top tb [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property -dict [list xsim.elaborate.xelab.more_options {-timescale 1ns/1ps}] [get_filesets sim_1]
# The archive includes generated products for its two custom packaged IPs.
# Their original IP repositories are absent; retain the supplied products.
# Regenerate only unlocked standard IPs, without changing any IP configuration.
generate_target all [get_ips -filter {IS_LOCKED == 0}]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation -simset sim_1 -mode behavioral
set simdir [file join $workspace fu_env coa lab3 lab3.sim sim_1 behav xsim]
close_sim
file copy -force [file join $simdir simulate.log] [file join $root results course.log]
set fh [open [file join $root results course.log] r]
set logtext [read $fh]
close $fh
if {[string first "Accepted" $logtext] < 0} {error "Course checker did not accept the cache"}
if {![regexp {In total ([0-9]+) requests:} $logtext -> requests] ||
    ![regexp {Total ([0-9]+) misses} $logtext -> misses] ||
    ![regexp {Total ([0-9]+) cycles} $logtext -> cycles]} {
    error "Could not parse official checker metrics"
}
set result [open [file join $root results course_metrics.txt] w]
puts $result "requests=$requests\nmisses=$misses\ncycles=$cycles"
puts $result "miss_rate_percent=[expr {100.0*$misses/$requests}]"
puts $result "cycles_per_request=[expr {1.0*$cycles/$requests}]"
close $result
close_project
puts "LAB3_COURSE_SIMULATION_FINISHED"
