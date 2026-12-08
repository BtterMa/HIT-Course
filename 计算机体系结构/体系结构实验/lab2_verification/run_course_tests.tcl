set root [file normalize [file dirname [info script]]]
set workspace [file normalize [file join $root ..]]
set project_dir [file join $workspace fu_env coa lab2]
open_project [file join $project_dir lab2.xpr]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property -dict [list xsim.elaborate.xelab.more_options {-timescale 1ns/1ps}] [get_filesets sim_1]
set tb_path [file join $project_dir lab2.srcs sim_1 imports new tb.v]
set fh [open $tb_path r]; set original_tb [read $fh]; close $fh
set status [catch {
    for {set case 0} {$case < 3} {incr case} {
        regsub -all {(?m)^`define[ \t]+TESTID[ \t]+[0-9]+[^\n]*} $original_tb {} body
        set fh [open $tb_path w]; puts $fh "`define TESTID $case\n$body"; close $fh
        launch_simulation -simset sim_1 -mode behavioral
        set logfile [file join $project_dir lab2.sim sim_1 behav xsim simulate.log]
        # Vivado 2019.2 names its run log simulate.log.
        if {![file exists $logfile]} {
            set logfile [file join $project_dir lab2.sim sim_1 behav xsim xsim.log]
        }
        close_sim
        file copy -force $logfile [file join $root results course_case${case}.log]
        set fh [open $logfile r]; set case_log [read $fh]; close $fh
        if {[string first "Accepted" $case_log] < 0 || [string first "You have done well" $case_log] < 0} {
            error "Course case $case failed; see $logfile"
        }
    }
} message options]
set fh [open $tb_path w]; puts -nonewline $fh $original_tb; close $fh
close_project
if {$status} {return -options $options $message}
puts "COURSE_SIMULATIONS_FINISHED"
