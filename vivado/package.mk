IVERILOG = iverilog -g2005 -Wall
BUILD    = build
TBS      = $(basename $(notdir $(wildcard SimSources/*_tb.v)))

.PHONY: all test clean $(TBS)

all: test

# Run every testbench (Icarus Verilog)
test: $(TBS)

$(TBS): | $(BUILD)
	cp DesignSources/*.mem $(BUILD)/
	$(IVERILOG) -o $(BUILD)/$@ -s $@ SimSources/$@.v $(wildcard DesignSources/*.v)
	cd $(BUILD) && vvp -n $@

$(BUILD):
	mkdir -p $(BUILD)

clean:
	rm -rf $(BUILD)
