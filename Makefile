# Simulation with Icarus Verilog (brew install icarus-verilog).
#   make test               run every testbench
#   make sim TB=clock_tb    run one testbench
#   make wave TB=clock_tb   run one and open the waveform (needs gtkwave)
#   make package            make the Vivado zip (build/ec311-dashboard.zip)

IVERILOG = iverilog -g2005 -Wall
BUILD    = build
SRC      = $(wildcard src/*.v)
TBS      = $(basename $(notdir $(wildcard testbenches/*_tb.v)))
PKG      = $(BUILD)/ec311-dashboard

.PHONY: all test sim wave package clean check-tb $(TBS)

all: test

# Every testbench, one line of results each
test: $(TBS)

$(TBS): | $(BUILD)
	@cp src/*.mem $(BUILD)/
	@$(IVERILOG) -o $(BUILD)/$@.vvp -s $@ $(SRC) testbenches/$@.v
	@printf "%-22s " $@; cd $(BUILD) && vvp -n $@.vvp | grep -E "ALL TESTS PASSED|TEST\(S\) FAILED" || echo "no result"

# One testbench, all of its output
check-tb:
	@test -n "$(TB)" || (echo "Usage: make sim TB=<testbench name>" && exit 1)

sim: check-tb | $(BUILD)
	@cp src/*.mem $(BUILD)/
	$(IVERILOG) -o $(BUILD)/$(TB).vvp -s $(TB) $(SRC) testbenches/$(TB).v
	cd $(BUILD) && vvp -n $(TB).vvp

wave: sim
	gtkwave $(BUILD)/$(TB).vcd

# Zip in the Lab 3 layout, to load in Vivado on a lab computer.
# Includes every day of price data in host/data/ and the Vivado scripts
# (paths changed to DesignSources/ and SimSources/). Never host/.env.
package: | $(BUILD)
	rm -rf $(PKG) $(PKG).zip
	mkdir -p $(PKG)/DesignSources $(PKG)/SimSources $(PKG)/constraints $(PKG)/host/data $(PKG)/host/lib
	cp src/*.v src/*.mem $(PKG)/DesignSources/
	cp testbenches/*_tb.v $(PKG)/SimSources/
	cp constraints/nexys_a7.xdc $(PKG)/constraints/
	cp vivado/README.txt $(PKG)/README.txt
	cp vivado/package.mk $(PKG)/Makefile
	cp host/replay.py host/fetch_prices.py host/README.md host/.env.example $(PKG)/host/
	cp host/data/*.csv $(PKG)/host/data/
	cp host/lib/*.whl $(PKG)/host/lib/
	sed -e 's/"src"/"DesignSources"/' host/make_font.py > $(PKG)/host/make_font.py
	cp -R docs $(PKG)/docs
	mkdir -p $(PKG)/vivado
	cp vivado/build_and_program.bat vivado/open_in_vivado.bat vivado/build.tcl vivado/program.tcl $(PKG)/vivado/
	sed -e 's/\$$repo src /$$repo DesignSources /' -e 's/\$$repo testbenches /$$repo SimSources /' \
	    vivado/create_project.tcl > $(PKG)/vivado/create_project.tcl
	cp vivado/send_prices.bat $(PKG)/
	cd $(BUILD) && zip -qr ec311-dashboard.zip ec311-dashboard
	@echo "Made $(PKG).zip"

$(BUILD):
	mkdir -p $(BUILD)

clean:
	rm -rf $(BUILD)
