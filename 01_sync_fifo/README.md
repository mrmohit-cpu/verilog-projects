# 01 - Synchronous FIFO

A parameterized single-clock FIFO with a self-checking, reference-model-based testbench.

## Interface

| Signal | Dir | Description |
|---|---|---|
| `clk`, `rst` | in | Clock, **synchronous active-high** reset |
| `wr_en`, `wr_data` | in | Write request and data |
| `rd_en` | in | Read request |
| `rd_data`, `rd_valid` | out | Read data (registered), valid one cycle after an accepted read |
| `full`, `empty` | out | Status (combinational from pointers) |
| `count` | out | Number of words stored (0 .. DEPTH) |
| `overflow`, `underflow` | out | One-cycle pulses: write attempted while full / read attempted while empty |

Parameters: `DATA_WIDTH` (default 8), `DEPTH` (default 16, **power of two, >= 2**).

## Behaviour contract (what the testbench verifies)

1. After reset: `empty=1`, `full=0`, `count=0`, `rd_valid=0`.
2. A write is accepted only if `wr_en && !full`; a read only if `rd_en && !empty`.
3. Writes while full and reads while empty are **ignored** (no state change) and raise `overflow` / `underflow` for one cycle.
4. Data comes out in the same order it went in (FIFO order), with a **1-cycle read latency**: accepted read at edge N -> `rd_data`/`rd_valid` valid after edge N.
5. Simultaneous read and write is accepted when the FIFO is neither full nor empty (occupancy unchanged). At full only the read is accepted; at empty only the write is accepted.
6. `count`, `full`, `empty` always agree with each other.

## Design notes

**Pointers with a wrap bit.** Both pointers are `log2(DEPTH)+1` bits wide. The lower bits address the memory; the extra MSB toggles each time the pointer wraps. Equal pointers (all bits) means *empty*; equal lower bits with different MSBs means *full*. This avoids wasting one memory slot, which the "leave one slot empty" scheme would.
Because DEPTH is a power of two, `count = wr_ptr - rd_ptr` is correct even across wrap-around thanks to modulo-2^(n+1) arithmetic.

**Registered read.** `rd_data` is a register loaded from the memory when a read is accepted. This matches how FPGA block RAM works (synchronous read) and gives clean timing. The cost is 1 cycle latency, signalled by `rd_valid`. A first-word-fall-through (FWFT) variant is a natural extension.

**Memory without reset.** The array has no reset so synthesis tools can map it to RAM. Reset only clears pointers and flags, so the stored data becomes unreachable (empty) rather than erased. `rd_data` is unknown (`x`) in simulation until the first read.

**Reset style.** Synchronous, active-high; the same convention is used for every project in this repository.

## Verification

`tb/sync_fifo_tb.v` is **self-checking**: it prints `TEST PASSED` or `TEST FAILED`.

- **Reference model + scoreboard.** A behavioural model tracks expected contents/occupancy and is compared against the DUT on *every* clock edge: `full`, `empty`, `count`, `rd_valid`, `rd_data`, `overflow`, `underflow`.
- **Race-free timing.** Inputs change on the falling edge; outputs are checked at the rising edge before the DUT's non-blocking updates.
- **Directed tests:** underflow, fill + overflow, drain + underflow, simultaneous r/w at empty / at full / mid-level, pointer wrap-around over many laps, reset with data stored.
- **Constrained random:** write-heavy, read-heavy, balanced and near-saturated traffic phases (fixed seed, reproducible), plus random mid-traffic resets.
- **Coverage counters with pass criteria:** the test *fails* if it never reaches full, empty, overflow, underflow, simultaneous r/w mid-level, or pointer wrap (so a weak stimulus cannot pass silently).
- **Parameter regression:** `make regress` repeats the whole test for DEPTH/WIDTH = 2x8, 4x8, 16x8, 64x32, 256x1, 1024x16.
- **Mutation check.** To confirm the testbench actually catches bugs, nine deliberate faults were injected into the RTL (wrong full logic, write/read allowed when full/empty, `rd_valid` stuck, wrong `count`, missing overflow flag, wrong read address, reset not clearing a pointer, wrong empty logic). All nine were detected (`TEST FAILED`).

![fill and drain waveform](docs/waveform_fill_drain.png)

## How to run

**Open-source flow (Linux / WSL / macOS) - used by CI:**
```bash
make sim        # run the testbench
make regress    # run all DEPTH/WIDTH configurations
make lint       # Verilator lint
make synth      # Yosys generic synthesis + cell statistics
make wave       # open waveform in GTKWave
```

**Vivado Simulator (xsim) - no board required (Windows):**
```bat
:: open the "Vivado Command Prompt", cd into 01_sync_fifo, then:
scripts\run_xsim.bat          :: batch run
scripts\run_xsim.bat gui      :: waveform GUI
```
Linux: `source <vivado>/settings64.sh && scripts/run_xsim.sh`.

**Vivado synthesis (optional, still no board):**
```bat
vivado -mode batch -source scripts/synth_vivado.tcl
```
Writes utilization and timing reports to `reports/` for an out-of-context run (the part number inside the script may need adjusting to a device in your installation).

## Status of each flow

| Flow | Status |
|---|---|
| Icarus Verilog 12 simulation + regression | Run and passing |
| Verilator lint (`-Wall`) | Clean |
| Yosys generic synthesis | Runs, 0 problems reported |
| Vivado xsim scripts, Vivado synthesis script | Provided, **not yet run by the author - run them and add your reports/screenshots** |

## Ideas to extend

- First-word-fall-through read mode
- `almost_full` / `almost_empty` programmable thresholds
- SystemVerilog assertions (SVA) for the contract above, runnable in xsim
- Asynchronous FIFO with Gray-coded pointers (next project)
