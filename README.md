# Systolic Matrix Multiplier

An 8x8 systolic-array matrix multiplier using FP8 (E3M4) arithmetic. Four 4x4 arrays form the 8x8 array, which can be controlled through start/done signals or an APB register interface. The project also provides an APB top level that reads and writes matrices through external memory interfaces.

## Project structure

```text
rtl/                    Synthesizable design
├── matmul_pkg.sv       Shared parameters and types
├── fp8/                FP8 arithmetic units
├── array/              4x4 and 8x8 systolic arrays
├── assertions/         Reusable top-level and processing-element checkers
├── apb_slave.sv        APB register interface
└── top/                RAM-backed, APB, and external-memory top levels
tb/                     Start/done and APB testbenches
├── include/            Shared testbench headers
└── uvm/                APB and external-memory UVM environments and tests
synth/                  Design Compiler script, constraints, and reports
UVM/                    Bundled UVM source for Verilator and Surfer setup
apb_vip-master/         APB interface and master verification IP
Makefile                Simulation, waveform, synthesis, and cleanup targets
```

## Quick start

Run these commands from the repository root. On Apporto, first run `source UVM/enable_surfer_verilator.sh`.

```bash
make uvm_verilator      # Part 1: exercise APB register writes and poll DONE
make ext_mem_test       # Part 2: check all 64 matrix C elements
make assertion_test     # Part 3: run with bound assertions and record a waveform
make surfer             # view the assertion_test waveform
```

## Requirements

The verification targets use Verilator for simulation and Surfer for viewing VCD waveforms. Put the executables on `PATH` or set the Makefile variables `VERILATOR` and `SURFER` to their paths. The Verilator builds use GNU Make, a C++ compiler, and the bundled UVM 2020.3.1 sources in `UVM/`.

## File dependencies

### RTL

| File | What it provides and what it uses |
|---|---|
| `rtl/matmul_pkg.sv` | Defines data and address widths, array parameters, and packed types. Compile it before files that import `matmul_pkg`. |
| `rtl/fp8/FP8_AddSub.sv` | Implements FP8 addition and subtraction. Its helper modules are defined in the same file. |
| `rtl/fp8/FP8_Mult.sv` | Implements FP8 multiplication. Its helper modules are defined in the same file. |
| `rtl/array/matmul.sv` | Defines `matmul_4x4_systolic`, its data and output logic, and its processing elements. Imports `matmul_pkg`. Each processing element's `seq_mac` uses `FP8_Mult` and `FP8_AddSub`. |
| `rtl/array/matmul_8x8.sv` | Defines `matmul_8x8_systolic` and sequences four `matmul_4x4_systolic` instances. Imports `matmul_pkg`. |
| `rtl/top/matmul_with_ram.sv` | Defines the shared `ram` module and start/done tops. The default `matrix_multiplication` instantiates the 4x4 array. `+define+MATMUL_8X8` selects `matrix_multiplication_8x8`, which instantiates the 8x8 array. Both tops instantiate `ram`. |
| `rtl/apb_slave.sv` | Implements the APB control and status registers. Imports `matmul_pkg` and defines the `REG_*` macros used by the APB top and testbench. Compile this file before both in the same compilation unit. |
| `rtl/top/matmul_with_apb.sv` | Defines `matrix_multiplication_8x8_apb`. Instantiates `apb_slave`, `matmul_8x8_systolic`, and six instances of `ram`. |
| `rtl/top/matmul_ext_mem.sv` | Defines `matmul_ext_mem` using `apb_slave` and `matmul_8x8_systolic`. External memories supply A and B and capture C. |

### Simulation and UVM

| File | Role and dependencies |
|---|---|
| `tb/include/fp8_ref_model.vh` | Standalone reference math for rounding, addition, multiplication, and exception flags. The start/done and external-memory tests use it to compute expected results. |
| `tb/include/matmul_test_utils.vh` | Shared RAM loading and result-checking tasks. It accesses the six RAM arrays directly through DUT instance `u_matmul`, so both 8x8 top levels must expose the expected instance and storage names. |
| `tb/matmul_with_ram_tb.v` | Instantiates `matrix_multiplication_8x8` and includes both shared headers. |
| `tb/matmul_apb_tb.v` | Instantiates `matrix_multiplication_8x8_apb`, uses the `REG_*` macros, and includes the shared RAM tasks. Its APB read and write tasks are local to the testbench. |
| `tb/uvm/apb_env_pkg.sv` | Defines `apb_drv`, `apb_env`, and `apb_test`. The driver adapts timing and returns read data; the environment configures one active `master_agt`; the test starts `control_seq` after reset. |
| `tb/uvm/apb_seq.svh` | Defines `apb_seq`. By default it writes matrix addresses and strides, writes START, then polls DONE. The external-memory test selects `START_ONLY` and `POLL_ONLY` on separate sequence instances. |
| `tb/uvm/apb_uvm_tb.sv` | Connects `apb_if` to `matrix_multiplication_8x8_apb`, supplies clock and reset, and publishes the virtual interface. |
| `tb/uvm/mem_env_pkg.sv` | Defines `mem_env`, which extends `apb_env` with the A, B, and C memory agents. Compile it after `apb_env_pkg.sv` and `mem_pkg.sv`. |
| `tb/uvm/mem_test_pkg.sv` | Defines `matmul_mem_test`. It uses the four-agent environment, APB and memory sequences, and `fp8_ref_model.vh` to predict C. |
| `tb/uvm/mem_uvm_tb.sv` | Instantiates `matmul_ext_mem`, one APB interface, and three memory interfaces. It binds them to the environment and runs `matmul_mem_test`. |

### Synthesis

All paths in this table are relative to `synth/`.

| File | What it uses or records |
|---|---|
| `run_dc.tcl` | Reads the package, FP8 units, and both array files. Uses Design Compiler and the FreePDK 45 nm cell library to synthesize `matmul_8x8_systolic`; sets clock and I/O delays directly on each run. |
| `matmul_8x8_systolic.sdc` | Exported timing constraints produced by `run_dc.tcl`. |
| `reports/area.rep` | Mapped cell counts and total area. |
| `reports/area_hierarchy.rep` | Mapped area broken down by design hierarchy. |
| `reports/check_timing.rep` | Timing setup and coverage checks, including unconstrained endpoints. |
| `reports/clocks.rep` | Clock definitions and periods. |
| `reports/constraints.rep` | Constraint violations for the synthesized design. |
| `reports/power.rep` | Estimated power for the mapped design and switching activity assumptions. |
| `reports/timing.rep` | Worst setup paths and their slack. |

## Start/done simulation

The start/done testbench exercises four 4x4 arrays tiled into an 8x8 array, with two RAMs per matrix.

| Test | What it checks |
|---|---|
| `ones` | A and B all 1.0, so every element of C is 8.0 (`0x60`). |
| `random` | Ten random FP8 matrix pairs, run back to back with no PE reset in between. |

Both tests check all 64 elements of C and the exception flags against a reference model that rounds after every multiply and add, in the same order as the hardware.

## APB simulation

The RAM-backed APB top exposes `PCLK`, `PRESETn`, `PADDR`, `PWRITE`, `PSEL`, `PENABLE`, `PWDATA`, `PRDATA`, and `PREADY`, plus the same RAM ports as the start/done top. Every register is 16 bits wide, `PADDR` is the register index, and `PREADY` is always 1.

| `PADDR` | Register | Bits | Access | Description |
|---|---|---|---|---|
| 1 | START | [0] | R/W1S | Write 1 to start. Stays 1 while the matmul runs and is cleared by hardware when it is done. Writing 0, or writing 1 while busy, has no effect. |
| 2 | DONE | [15] | R | Set when the operation finishes, cleared when the next one starts. |
| 3 | FLAGS | [4:0] | R | Exception flags {Overflow, Underflow, DivideByZero, Invalid, Inexact}, held after the operation and cleared at the next start. |
| 4 / 5 / 6 | ADDR_A / ADDR_B / ADDR_C | [9:0] | R/W | RAM address of the first column of A, row of B, or column of C. Reset value 0. |
| 7 / 8 / 9 | STRIDE_A / STRIDE_B / STRIDE_C | [7:0] | R/W | Address step between columns of A, rows of B, or columns of C. Reset value 1. |

Unused bits and unmapped indices read as 0. The testbench writes the addresses and strides, writes START, polls DONE (`rdata[15]`), then reads FLAGS.

| Test | What it checks |
|---|---|
| `ones` | A and B all 1.0 at nonzero addresses with strides 1, 2, and 3, so every element of C is 8.0 (`0x60`) and FLAGS is `00000`. |
| `exception` | A and B all 1.0 except A[0][0] = B[0][0] = 8.0, at the same addresses and strides. 8.0 x 8.0 overflows FP8, so C[0][0] is +infinity (`0x70`), the rest of row 0 and column 0 is 15.0 (`0x6E`), and FLAGS reads `10001` (Overflow, Inexact). |

Each test checks all 64 elements of C against hand-calculated values and checks FLAGS read over APB.

### APB UVM simulation and debugging

```bash
make uvm_verilator
make uvm_verilator UVM_ARGS='+UVM_PHASE_TRACE'
make uvm_verilator_debug                  # enable all diagnostics listed below
```

Verilator writes its executable to `build/uvm_verilator/Vapb_uvm_tb`.

| Diagnostic | Simulator arguments |
|---|---|
| Print the complete UVM topology after elaboration | `+MATMUL_PRINT_TOPOLOGY` |
| Trace configuration and resource database accesses | `+UVM_CONFIG_DB_TRACE +UVM_RESOURCE_DB_TRACE` |
| Print the environment component using `env.print()` | `+MATMUL_PRINT_ENV` |
| Print `control_seq`, including addresses, strides, and poll limit | `+MATMUL_PRINT_SEQ` |
| Trace phase objections | `+UVM_OBJECTION_TRACE` |
| Trace phase execution | `+UVM_PHASE_TRACE` |
| Enable high verbosity, including the sequence start message | `+UVM_VERBOSITY=UVM_HIGH` |

## External-memory DUT and UVM environment

Run `make lint_ext_mem` to elaborate `matmul_ext_mem` with Verilator. The APB register map is the same as the RAM-backed APB top. All three memory interfaces share `clk = PCLK` and active-high `reset = ~PRESETn`.

| Matrix | Transfer on the rising edge of `clk` |
|---|---|
| A | For each asserted `a_mem_access[i]`, sample the 10-bit `a_addr[i]` and return a registered 32-bit word on `a_data[i]` for the following cycle. Each word holds four rows of one A column. |
| B | For each asserted `b_mem_access[i]`, sample `b_addr[i]` and return a registered word on `b_data[i]` for the following cycle. Each word holds four columns of one B row. |
| C | When `c_data_available` is high, store both 32-bit words of `c_data_out` at the shared `c_addr`. Together they form one C column. |

Bank index 0 carries rows or columns 0–3 and index 1 carries 4–7. Within each word the lowest byte holds the first element. Each input bank reads eight words at its programmed stride. Bank 1 starts four cycles after bank 0, so their addresses and enables are independent. C writes eight columns at its own programmed stride.

### Memory UVM files

The memory agent uses four files so that the interface, package, data objects, and components have distinct roles.

| File | Contents |
|---|---|
| `tb/uvm/mem/mem_if.sv` | Two-bank memory interface. Compile it after `rtl/matmul_pkg.sv` and before `mem_pkg.sv`. |
| `tb/uvm/mem/mem_pkg.sv` | Package imports, exports, and includes for the memory verification code. |
| `tb/uvm/mem/mem_items.svh` | Operation and bank types, `mem_transaction`, and `mem_seq`. |
| `tb/uvm/mem/mem_components.svh` | `mem_sequencer`, `mem_driver`, and `mem_agent`. |

Add `tb/uvm/mem` to the compiler's include path. Configure each agent as follows:

| Agent | Configuration DB field `mode` | Interface wiring |
|---|---|---|
| A | `mem_pkg::MEM_READ` | Connect `a_addr` and `a_mem_access` to `addr` and `enable`. Drive DUT input `a_data` from `read_data`. |
| B | `mem_pkg::MEM_READ` | Connect `b_addr` and `b_mem_access` to `addr` and `enable`. Drive DUT input `b_data` from `read_data`. |
| C | `mem_pkg::MEM_WRITE` | Connect `c_data_out` to `write_data`, replicate `c_addr` on both bank addresses, and replicate `c_data_available` on both enable bits. |

Set `mode` with `uvm_config_db#(mem_pkg::mem_operation)` and `vif` with `uvm_config_db#(virtual mem_if)` for each instance. Preload A and B through `agent.driver.mem_model[bank][word_address]` before START and inspect C through the same field after DONE. Each bank holds 1024 four-byte words. To access one FP8 element, use `mem_model[bank][word_address][lane]` with lane 0–3.

After the APB sequence writes START, the external-memory test runs a `mem_seq` on each agent's `sequencer` while it polls DONE. Each `mem_transaction` records one enabled rising edge, including both addresses, the bank enable mask, operation, and data for the active banks. Reset clears the registered read outputs and suppresses writes; memory contents survive reset.

Run `make mem_agent_test` for the standalone A/B/C agent regression covering consecutive transfers, inactive banks, idle cycles, and reset.

### End-to-end external-memory test

Create `mem_env_pkg::mem_env` in the test. It inherits the APB `agent` and its falling-edge driver from `apb_env` and creates three memory agents, with A and B configured for reads and C for writes. For a test that names the environment `env`, bind each virtual interface in `uvm_config_db` before `run_test()`:

| Instance path | Field | Interface type |
|---|---|---|
| `uvm_test_top.env` | `apb_vif` | `virtual apb_if` |
| `uvm_test_top.env.a_agent` | `vif` | `virtual mem_if` for matrix A |
| `uvm_test_top.env.b_agent` | `vif` | `virtual mem_if` for matrix B |
| `uvm_test_top.env.c_agent` | `vif` | `virtual mem_if` for matrix C |

Run `make ext_mem_test`, or `make ext_mem_test SEED=42` to select a different random matrix pair. The test generates two 8x8 matrices of finite FP8 values and rounds each multiply and add with the shared E3M4 reference model. It preloads the agents, programs the APB registers, and runs the three memory responders concurrently while polling DONE. After DONE, it checks all 64 elements of C and reports the row, column, word address, expected byte, and observed byte for each mismatch.

## Assertion reuse

The assertion files are reusable checkers rather than duplicates of the UVM scoreboard.

| File | Role |
|---|---|
| `rtl/assertions/matmul_assertions.sv` | Four top-level assertions checking output write validity, address progression, DONE pulse duration, and completion timing. |
| `rtl/assertions/pe_assertions.sv` | Four PE-level assertions checking operand propagation and reset behavior. Bound to all 64 processing elements. |
| `tb/uvm/mem_uvm_tb.sv` | Conditional fault injection using force/release and VCD waveform dumping. |

### Top-level assertions

- `C_WRITE_ACTIVE`: Matrix C writes occur only during an active multiplication.
- `C_ADDR_STRIDE`: The first write matches the base sampled on the last idle clock edge. Each accepted write advances the expected address by the stride sampled on that write.
- `DONE_PULSE`: The internal DONE signal is asserted for only one clock cycle.
- `DONE_WRITE_COUNT`: DONE occurs immediately after the eighth accepted output column write.

### PE-level assertions

- `PE_A_FORWARD`: Registered propagation of operand A.
- `PE_B_FORWARD`: Registered propagation of operand B.
- `PE_FORWARD_RESET`: Reset clears both operand forwarding registers.
- `PE_ACC_RESET`: Reset clears the accumulator output.

The SystemVerilog `bind` statement reuses the PE checker across all four 4x4 systolic tiles, resulting in 64 checker instances and 256 PE-level assertion instances.

### Assertion simulation

On Apporto, first run `source UVM/enable_surfer_verilator.sh`. Then, from the repository root:

```bash
# Elaborate one 4x4 tile and verify its 16 distinct PE checker paths
make tile_bind_test

# Normal assertion-enabled simulation
make assertion_test SEED=33

# Intentional fault injection
make fault_inject SEED=33

# View the normal simulation waveform
make surfer

# View the fault-injection waveform
make surfer WAVE=build/assertion_test/fault_inject.vcd
```

The normal and fault-injection simulations use Verilator with assertions and waveform tracing enabled (`--assert --trace --trace-depth 4`). The normal target rejects unexpected assertion failures; the fault-injection target requires exactly one expected `C_WRITE_ACTIVE` failure and verifies the injection, failure, and release order.

### Recorded validation results

The following results were recorded on Apporto using Verilator 5.054, Surfer 0.7.0, and GCC 14.2.1 with seed 33:

- All 64 matrix C elements matched the reference model.
- All 64 PE checker instances were successfully instantiated.
- No assertion failures occurred during the normal simulation.
- Both simulations reported zero UVM errors and zero UVM fatals.
- During fault injection, `c_data_available` was forced high at 80 ns while the DUT was idle.
- `C_WRITE_ACTIVE` detected the intentional violation at 90 ns.
- The signal was released at 100 ns, and the matrix computation subsequently completed successfully.

## Synthesis

`make synth` targets the 8x8 array and its sequencing logic. This separate synthesis flow requires Synopsys Design Compiler (`dc_shell-t`) and the OSU FreePDK 45 nm library.

```bash
export PDK_DIR=/path/to/FreePDK45  # usually set by the course environment
make synth                         # 1000 MHz target
CLK_MHZ=500 make synth             # use a different target clock
```

## Output files and cleanup

Paths are relative to the repository root.

| Command | Log | Other outputs |
|---|---|---|
| `make uvm_verilator` | Verilator/UVM terminal output | `build/uvm_verilator/Vapb_uvm_tb` and C++ build files |
| `make mem_agent_test` | `build/mem_agent_test/simulation.log` | Verilator executable and build files |
| `make ext_mem_test` | `build/ext_mem_test/simulation.log` | Verilator executable and build files |
| `make tile_bind_test` | `build/assertion_test/tile/tile_bind.log` | The 16 PE checker paths for a standalone 4x4 tile |
| `make assertion_test` | `build/assertion_test/assertion_test.log` | `build/assertion_test/assertion_test.vcd` and PE binding information in the log |
| `make fault_inject` | `build/assertion_test/fault_inject.log` | `build/assertion_test/fault_inject.vcd`, expected assertion failure, and recovery information in the log |
| `make synth` | `synth/synth.log` | Reports in `synth/reports/` and netlist `synth/matmul_8x8_systolic.ddc` |

`make clean` removes simulation build directories and synthesis scratch files. It keeps synthesis reports, the netlist, and exported constraints.
