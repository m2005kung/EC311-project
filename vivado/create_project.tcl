# create_project.tcl: makes the Vivado project only (about 10 seconds).
# Then open build/vivado/ec311_dashboard.xpr in Vivado and click
# Generate Bitstream. build.tcl runs this first, then builds everything.
#
# In the Vivado Tcl Console:
#     cd C:/EC311-project
#     source vivado/create_project.tcl

set repo     [file normalize [file join [file dirname [info script]] ..]]
set part     xc7a100tcsg324-1
set proj_dir [file join $repo build vivado]

puts "== Repo: $repo"

# ---------- Project and source files ----------
create_project ec311_dashboard $proj_dir -part $part -force

add_files [glob [file join $repo src *.v]]
foreach rom_file [glob [file join $repo src *.mem]] {
    add_files $rom_file
}
add_files -fileset constrs_1 [file join $repo constraints nexys_a7.xdc]
set_property top top [current_fileset]

add_files -fileset sim_1 [glob [file join $repo testbenches *.v]]
set_property top screen_layout_tb [get_filesets sim_1]

update_compile_order -fileset sources_1

puts "== Project: [file join $proj_dir ec311_dashboard.xpr]"
