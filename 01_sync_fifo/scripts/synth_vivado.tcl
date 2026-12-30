# Out-of-context synthesis: no board, no constraints, no top-level pins needed.
# Run from the project folder:
#   vivado -mode batch -source scripts/synth_vivado.tcl
# Change PART to any device available in your installation
# (Artix-7 xc7a35t is part of the free WebPACK install).
set PART xc7a35tcpg236-1
file mkdir reports
read_verilog rtl/sync_fifo.v
synth_design -top sync_fifo -part $PART -mode out_of_context \
    -generic DATA_WIDTH=32 -generic DEPTH=512
create_clock -period 10.0 -name clk [get_ports clk]
report_utilization    -file reports/utilization.rpt
report_timing_summary -file reports/timing.rpt
puts "Reports written to reports/"
