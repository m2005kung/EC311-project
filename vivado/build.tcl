# build.tcl: makes the Vivado project and the bitstream in one step.
#
# In the Vivado Tcl Console (bottom of the Vivado window):
#     cd C:/Users/<you>/EC311-project        (use / not \)
#     source vivado/build.tcl
#
# Or from a command prompt, with Vivado on the PATH:
#     vivado -mode batch -source vivado/build.tcl
#
# Output:
#     build/top.bit           the bitstream (program it with vivado/program.tcl)
#     build/timing.txt        timing report
#     build/vivado/           the Vivado project (open ec311_dashboard.xpr to look around)
#
# Takes about 5 to 10 minutes. Every run starts a fresh project.

set repo     [file normalize [file join [file dirname [info script]] ..]]
set part     xc7a100tcsg324-1
set proj_dir [file join $repo build vivado]

puts "== Repo: $repo"

# ---------- Project and source files ----------
create_project ec311_dashboard $proj_dir -part $part -force

add_files [glob [file join $repo src *.v]]
add_files [file join $repo src font_8x16.mem]
add_files -fileset constrs_1 [file join $repo constraints nexys_a7.xdc]
set_property top top [current_fileset]

add_files -fileset sim_1 [glob [file join $repo testbenches *.v]]
set_property top tb_screen_layout [get_filesets sim_1]

update_compile_order -fileset sources_1

# ---------- Synthesis ----------
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    error "Synthesis failed. Open build/vivado/ec311_dashboard.xpr and look at the Messages tab."
}

# ---------- Implementation and bitstream ----------
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    error "Implementation failed. Open build/vivado/ec311_dashboard.xpr and look at the Messages tab."
}

# ---------- Copy the results to build/ ----------
set bit [file join $proj_dir ec311_dashboard.runs impl_1 top.bit]
file copy -force $bit [file join $repo build top.bit]

open_run impl_1
report_timing_summary -file [file join $repo build timing.txt]
set wns [get_property STATS.WNS [get_runs impl_1]]

puts ""
puts "== Done: [file join $repo build top.bit]"
if {$wns < 0} {
    puts "== Timing: FAILED (worst slack $wns ns). The board may still work. See build/timing.txt."
} else {
    puts "== Timing: met (worst slack $wns ns)"
}
puts "== Next: source vivado/program.tcl (board on and plugged in)"
