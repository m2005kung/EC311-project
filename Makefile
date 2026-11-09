# Simulation with Icarus Verilog (brew install icarus-verilog).
# Usage: make sim TB=tb_debounce
#        make wave TB=tb_debounce   (opens the waveform, needs gtkwave)

SRC   := $(wildcard src/*.v)
BUILD := build

.PHONY: sim wave clean check-tb

check-tb:
	@test -n "$(TB)" || (echo "Usage: make sim TB=<testbench name>" && exit 1)

sim: check-tb
	@mkdir -p $(BUILD)
	iverilog -g2012 -Wall -o $(BUILD)/$(TB).vvp -s $(TB) $(SRC) testbenches/$(TB).v
	@cp src/*.mem $(BUILD)/ 2>/dev/null || true
	cd $(BUILD) && vvp $(TB).vvp

wave: sim
	gtkwave $(BUILD)/$(TB).vcd

clean:
	rm -rf $(BUILD)
