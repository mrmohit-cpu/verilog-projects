#!/usr/bin/env bash
# Run the testbench in Vivado Simulator (xsim). Requires: source <vivado>/settings64.sh
set -e
mkdir -p sim && cd sim
xvlog ../rtl/sync_fifo.v ../tb/sync_fifo_tb.v
xelab -debug typical tb_sync_fifo -s tb_snap
if [ "${1:-}" = "gui" ]; then xsim tb_snap -gui; else xsim tb_snap -runall; fi
