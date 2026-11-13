# program.tcl: loads build/top.bit onto the Nexys A7 over the USB cable.
#
# Turn the board on, plug in the USB cable, then in the Vivado Tcl Console:
#     source vivado/program.tcl
#
# Run vivado/build.tcl first. The board forgets the design when it loses
# power, so program it again after each power-up.

set repo [file normalize [file join [file dirname [info script]] ..]]
set bit  [file join $repo build top.bit]

if {![file exists $bit]} {
    error "$bit not found. Run: source vivado/build.tcl"
}

# open_hw_manager is the new name (Vivado 2020 and later); open_hw is the old one
if {[catch {open_hw_manager}]} { open_hw }
connect_hw_server
open_hw_target

set device [lindex [get_hw_devices xc7a100t*] 0]
if {$device eq ""} {
    error "No xc7a100t found. Is the board on, and is the cable in the PROG/UART port?"
}
current_hw_device $device
set_property PROGRAM.FILE $bit $device
program_hw_devices $device

close_hw_target
disconnect_hw_server
puts "== Programmed $bit"
