# 调用示例：vivado -mode batch -source cpu_extra/integrate.tcl -tclargs 模板路径/thinpad_top.xpr ?build?
# 请对官方模板的副本执行：脚本会更新工程中的源文件集合。
if {$argc < 1} { error "Usage: -tclargs template.xpr ?build?" }
set rtl [file normalize [file dirname [info script]]]
set project [file normalize [lindex $argv 0]]
if {![file exists $project]} { error "Template project does not exist: $project" }
open_project $project
if {[get_property top [get_filesets sources_1]] ne "thinpad_top"} {
    close_project
    error "Expected the official thinpad_top project; refusing to modify an unrelated course project"
}
set connected 0
foreach f [get_files -quiet *thinpad_top.v] {
    set fh [open $f r]
    set body [read $fh]
    close $fh
    if {[regexp {mycpu_top\s+[a-zA-Z_]} $body]} {set connected 1}
}
if {!$connected} {
    close_project
    error "Template has no mycpu_top instance. Use the course EX1 SoC, not the upstream peripheral demo"
}
# 仅替换模板 CPU，保留官方 SoC、SRAM/串口控制器以及引脚约束。
foreach f [get_files -quiet *mycpu_top.v] {
    if {[file normalize $f] ne [file join $rtl mycpu_top.v]} {remove_files $f}
}
add_files -norecurse [list [file join $rtl mycpu_top.v] [file join $rtl extra_fetch.v]]
update_compile_order -fileset sources_1
puts "EXTRA_CPU_IMPORTED top=[get_property top [get_filesets sources_1]]"
if {$argc > 1 && [lindex $argv 1] eq "build"} {
    reset_run synth_1
    launch_runs synth_1 -jobs 4
    wait_on_run synth_1
    if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
        error "Synthesis failed: [get_property STATUS [get_runs synth_1]]"
    }
    launch_runs impl_1 -to_step write_bitstream -jobs 4
    wait_on_run impl_1
    if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
        error "Implementation failed: [get_property STATUS [get_runs impl_1]]"
    }
    open_run impl_1
    report_timing_summary -file [file join [get_property DIRECTORY [get_runs impl_1]] extra_timing.rpt]
    puts "EXTRA_BITSTREAM_DIRECTORY=[get_property DIRECTORY [get_runs impl_1]]"
}
close_project
