# Verilog Projects

![CI](https://github.com/mrmohit-cpu/verilog-projects/actions/workflows/ci.yml/badge.svg)

RTL designs with self-checking testbenches, focused on **design and module-level verification**.
Everything simulates without any FPGA board, using Icarus Verilog (CI) or the Vivado Simulator.

| # | Project | Concepts | Status |
|---|---------|----------|--------|
| 01 | [Synchronous FIFO](01_sync_fifo) | Pointers with wrap bit, registered read, reference-model scoreboard, functional coverage | Done |

## Repository conventions

- `rtl/` synthesizable code, `tb/` testbenches, `docs/` diagrams and waveforms, `scripts/` tool scripts.
- Synchronous, active-high reset; non-blocking (`<=`) in sequential logic, blocking (`=`) in combinational logic.
- Every testbench is self-checking and prints `TEST PASSED` / `TEST FAILED`.
- Every project has `make sim`, `make regress`, `make lint`.

## Run everything
```bash
bash scripts/run_all.sh
```

## Waveform
![image alt](https://github.com/mrmohit-cpu/verilog-projects/blob/e93fafad0f5250bdb6dbc512465304dd69043fa2/01_sync_fifo/docs/waveform.png)

## Tools
Icarus Verilog 12 | Verilator | Yosys | Vivado Simulator (xsim) | GTKWave

## License
MIT
