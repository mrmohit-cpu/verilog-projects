# Makefile for sync_fifo (Icarus Verilog / Verilator / Yosys)
RTL = rtl/sync_fifo.v
TB  = tb/sync_fifo_tb.v
TOP = tb_sync_fifo

.PHONY: sim regress wave lint synth clean

sim:
	mkdir -p sim
	iverilog -g2012 -Wall -o sim/a.vvp $(RTL) $(TB)
	vvp -n sim/a.vvp | tee sim/sim.log
	@grep -q "TEST PASSED" sim/sim.log

# Run several parameter configurations (depth / width corners)
regress:
	mkdir -p sim
	@set -e; for cfg in "2 8" "4 8" "16 8" "64 32" "256 1" "1024 16"; do \
	  set -- $$cfg; \
	  echo "--- DEPTH=$$1 DATA_WIDTH=$$2 ---"; \
	  iverilog -g2012 -Wall -P$(TOP).DEPTH=$$1 -P$(TOP).DATA_WIDTH=$$2 -o sim/r.vvp $(RTL) $(TB); \
	  vvp -n sim/r.vvp > sim/r.log; \
	  grep -E "TEST (PASSED|FAILED)" sim/r.log; \
	  grep -q "TEST PASSED" sim/r.log; \
	done; echo "ALL CONFIGS PASSED"

wave:
	gtkwave sim/sync_fifo.vcd &

lint:
	verilator --lint-only -Wall -Wno-DECLFILENAME $(RTL) --top-module sync_fifo

synth:
	yosys -p "read_verilog $(RTL); synth -top sync_fifo; stat"

clean:
	rm -rf sim
