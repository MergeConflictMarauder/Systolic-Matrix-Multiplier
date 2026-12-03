# Systolic-Matrix-Multiplier

A systolic-array matrix multiplier built on FP8 (E3M4) arithmetic. The 8x8 array combines four 4x4 arrays and supports start/done or APB control.

## Project structure

```text
rtl/                    Synthesizable design
├── matmul_pkg.sv       Shared parameters and types
├── fp8/                FP8 arithmetic units
├── array/              4x4 and 8x8 systolic arrays
├── apb_slave.sv        APB register interface
└── top/                RAM-backed top levels and the external-memory APB top
tb/                     Start/done and APB testbenches
├── include/            Shared testbench headers
└── uvm/                APB master environment and UVM testbench
synth/                  Design Compiler script, constraints, and reports
Makefile                Simulation, waveform, synthesis, and cleanup targets
```

Run `make` from the repository root. It compiles the start/done design by default. Set `DESIGN=apb` to select the APB design.

## File dependencies

| RTL file | What it provides and what it uses |
|---|---|
| `rtl/matmul_pkg.sv` | Defines data and address widths, array parameters, and packed types. Compile it before the files that import `matmul_pkg`. |
| `rtl/fp8/FP8_AddSub.sv` | Implements FP8 addition and subtraction. Its helper modules are defined in the same file. |
| `rtl/fp8/FP8_Mult.sv` | Implements FP8 multiplication. Its helper modules are defined in the same file. |
| `rtl/array/matmul.sv` | Defines `matmul_4x4_systolic`, its data and output logic, and its processing elements. Imports `matmul_pkg`. Each processing element's `seq_mac` uses `FP8_Mult` and `FP8_AddSub`. |
| `rtl/array/matmul_8x8.sv` | Defines `matmul_8x8_systolic` and sequences four `matmul_4x4_systolic` instances from `matmul.sv`. Imports `matmul_pkg`. |
| `rtl/top/matmul_with_ram.sv` | Imports `matmul_pkg` and defines the shared `ram` module plus one start/done top. The default `matrix_multiplication` instantiates the 4x4 array. `+define+MATMUL_8X8` selects `matrix_multiplication_8x8`, which instantiates the 8x8 array. Both tops instantiate `ram`. |
| `rtl/apb_slave.sv` | Implements the APB control and status registers. Imports `matmul_pkg` and defines the `REG_*` preprocessor macros used by the APB top and testbench. Compile this file before both in the same compilation unit. |
| `rtl/top/matmul_with_apb.sv` | Defines `matrix_multiplication_8x8_apb`. Imports `matmul_pkg` and instantiates `apb_slave`, `matmul_8x8_systolic`, and six instances of `ram` from `matmul_with_ram.sv`. |
| `rtl/top/matmul_ext_mem.sv` | Defines `matmul_ext_mem`. Its two child instances are `apb_slave` and `matmul_8x8_systolic`. External memories supply A and B and capture C. |

| Simulation file | What it uses |
|---|---|
| `tb/include/fp8_ref_model.vh` | Standalone reference math for rounding, addition, multiplication, and exception flags. The start/done testbench includes it to compute expected results. |
| `tb/include/matmul_test_utils.vh` | Shared RAM loading and result-checking tasks. It accesses the six RAM arrays directly through the DUT instance `u_matmul`, so both 8x8 top levels must expose the expected instance and storage names. |
| `tb/matmul_with_ram_tb.v` | Instantiates `matrix_multiplication_8x8` and includes both shared headers. |
| `tb/matmul_apb_tb.v` | Instantiates `matrix_multiplication_8x8_apb`, uses the `REG_*` macros from `apb_slave.sv`, and includes the shared RAM tasks. The testbench defines its APB read and write tasks locally. |
| `tb/uvm/apb_env_pkg.sv` | Defines `matmul_apb_driver`, `matmul_apb_env`, and `matmul_apb_test`. The driver adapts the VIP timing and returns read data; the environment configures one active `apb_master_agent`; the test starts the control sequence after reset. |
| `tb/uvm/apb_seq.svh` | Defines `matmul_apb_seq`. By default it writes the matrix addresses and strides, writes START, then polls DONE. The external-memory test selects `START_ONLY` and `POLL_ONLY` on separate sequence instances. |
| `tb/uvm/apb_uvm_tb.sv` | Connects the VIP's `apb_if` to `matrix_multiplication_8x8_apb`, supplies clock and reset, and publishes the virtual interface. |
| `tb/uvm/mem_test_pkg.sv` | Defines `matmul_mem_test`. It uses the four-agent environment, the APB and memory sequences, and `fp8_ref_model.vh` to predict C. |
| `tb/uvm/mem_uvm_tb.sv` | Instantiates `matmul_ext_mem`, one APB interface, and three memory interfaces. It binds them to the environment and runs `matmul_mem_test`. |
| `Makefile` | Compiles the selected testbench and its RTL with `MATMUL_8X8` and adds `tb/include/` to the include path. `make synth` invokes `synth/run_dc.tcl`. |

All synthesis paths below are relative to `synth/`.

| Synthesis file | What it uses or records |
|---|---|
| `run_dc.tcl` | Reads the package, FP8 units, and both array files. Uses Design Compiler and the FreePDK 45 nm cell library to synthesize `matmul_8x8_systolic`. The Tcl script sets the clock and I/O delays. |
| `matmul_8x8_systolic.sdc` | Exported timing constraints produced by `run_dc.tcl`. The Tcl script sets constraints directly on each run. |
| `reports/area.rep` | Mapped cell counts and total area. |
| `reports/area_hierarchy.rep` | Mapped area broken down by design hierarchy. |
| `reports/check_timing.rep` | Timing setup and coverage checks, including unconstrained endpoints. |
| `reports/clocks.rep` | Clock definitions and periods. |
| `reports/constraints.rep` | Constraint violations for the synthesized design. |
| `reports/power.rep` | Estimated power for the mapped design and switching activity assumptions. |
| `reports/timing.rep` | Worst setup paths and their slack. |

`README.md` documents the project and commands. `.gitignore` filters local editor files and generated EDA outputs such as simulator executables, logs, waveforms, and netlists.

## Requirements

Synopsys **VCS** (to compile and simulate) and **Verdi** (to view waveforms) must be on your `PATH`.
Synthesis needs **Design Compiler** (`dc_shell-t`) and the OSU FreePDK 45 nm library (`PDK_DIR` set).

## Start/done simulation

The start/done top level uses four 4x4 arrays tiled into an 8x8 array, with two RAMs per matrix. Pass the test name after the make target.

```bash
make run ones           # compile and simulate one test
make run random SEED=7  # random test with a different seed (default 1)
make waves random       # simulate and open the waveform in Verdi
make run_all            # run both tests and print a PASS/FAIL summary
```

| Test | What it checks |
|---|---|
| `ones` | A and B all 1.0, so every element of C is 8.0 (`0x60`). |
| `random` | 10 random FP8 matrix pairs, run back to back with no PE reset in between. |

Both tests check all 64 elements of C and the exception flags against a reference model that rounds after every multiply and add, in the same order as the hardware. If no test is named, `ones` is used.

## External-memory DUT

Run `make lint_ext_mem` to elaborate `matmul_ext_mem` with Verilator. The APB register map is the same as the RAM-backed APB top. All three memory interfaces share `clk = PCLK` and active-high `reset = ~PRESETn`.

| Matrix | Transfer on the rising edge of `clk` |
|---|---|
| A | For each asserted `a_mem_access[i]`, sample the 10-bit `a_addr[i]` and return a registered 32-bit word on `a_data[i]` for the following cycle. Each word holds four rows of one A column. |
| B | For each asserted `b_mem_access[i]`, sample `b_addr[i]` and return a registered word on `b_data[i]` for the following cycle. Each word holds four columns of one B row. |
| C | When `c_data_available` is high, store both 32-bit words of `c_data_out` at the shared `c_addr`. Together they form one C column. |

Bank index 0 carries rows or columns 0–3 and index 1 carries 4–7. Within each word the lowest byte holds the first element. Each input bank reads eight words at its programmed stride. Bank 1 starts four cycles after bank 0, so their addresses and enables are independent. C writes eight columns at its own programmed stride.

### UVM memory slave agent

`tb/uvm/mem/mem_if.sv` defines the two-bank bus. Compile it after `rtl/matmul_pkg.sv` and before `tb/uvm/mem/mem_pkg.sv`. The package includes the direction and bank types, transaction, sequencer, reactive sequence, driver, and agent. Add `tb/uvm/mem` to the compiler's include path.

| Agent | Configuration DB field `mode` | Interface wiring |
|---|---|---|
| A | `mem_pkg::MEM_READ` | Connect `a_addr` and `a_mem_access` to `addr` and `enable`. Drive DUT input `a_data` from `read_data`. |
| B | `mem_pkg::MEM_READ` | Connect `b_addr` and `b_mem_access` to `addr` and `enable`. Drive DUT input `b_data` from `read_data`. |
| C | `mem_pkg::MEM_WRITE` | Connect `c_data_out` to `write_data`, replicate `c_addr` on both bank addresses, and replicate `c_data_available` on both enable bits. |

Set `mode` with `uvm_config_db#(mem_pkg::mem_mode_e)` and `vif` with `uvm_config_db#(virtual mem_if)` for each instance. Preload A and B through `agent.driver.mem_model[bank][word_address]` before START and inspect C through the same field after DONE. Each bank holds 1024 four-byte words. To access one FP8 element, use `mem_model[bank][word_address][lane]` with lane 0–3.

Start a `mem_reactive_seq` on each agent's `sequencer` before enabling the DUT. Each `mem_transaction` records one enabled rising edge, including both addresses, the bank enable mask, operation, and data for the active banks. Reset clears the registered read outputs and suppresses writes. Memory contents survive reset.

Run `make mem_agent_test` for the standalone A/B/C agent regression covering consecutive transfers, inactive banks, idle cycles, and reset.

### External-memory UVM environment

Compile `tb/uvm/mem_env_pkg.sv` after `apb_env_pkg.sv` and `mem_pkg.sv`. Create `mem_env_pkg::matmul_mem_env` in the test. It inherits the APB `master_agent` and its falling-edge driver from `matmul_apb_env` and creates three memory agents, with A and B configured for reads and C for writes.

For a test that names the environment `env`, bind each virtual interface in `uvm_config_db` before `run_test()`.

| Instance path | Field | Interface type |
|---|---|---|
| `uvm_test_top.env` | `apb_vif` | `virtual apb_if` |
| `uvm_test_top.env.a_agent` | `vif` | `virtual mem_if` for matrix A |
| `uvm_test_top.env.b_agent` | `vif` | `virtual mem_if` for matrix B |
| `uvm_test_top.env.c_agent` | `vif` | `virtual mem_if` for matrix C |

Run `make ext_mem_test` for the end-to-end Verilator test, or `make ext_mem_test SEED=42` to select a different random matrix pair. The test generates two 8×8 matrices of finite FP8 values and rounds each multiply and add with the shared E3M4 reference model. It preloads the agents, programs the APB registers, and runs the three memory responders concurrently while polling DONE. After DONE, it checks all 64 elements of C and reports the row, column, word address, expected byte, and observed byte for each mismatch.

## APB simulation

The APB top level exposes `PCLK`, `PRESETn`, `PADDR`, `PWRITE`, `PSEL`, `PENABLE`, `PWDATA`, `PRDATA`, and `PREADY`, plus the same RAM ports as the start/done top level.

Every register is 16 bits wide and `PADDR` is the register index. `PREADY` is always 1.

| `PADDR` | Register | Bits | Access | Description |
|---|---|---|---|---|
| 1 | START | [0] | R/W1S | Write 1 to start. Stays 1 while the matmul runs and is cleared by hardware when it is done. Writing 0, or writing 1 while busy, has no effect. |
| 2 | DONE | [15] | R | Set when the operation finishes, cleared when the next one is started. |
| 3 | FLAGS | [4:0] | R | Exception flags {Overflow, Underflow, DivideByZero, Invalid, Inexact}, held after the operation, cleared at the next start. |
| 4 / 5 / 6 | ADDR_A / ADDR_B / ADDR_C | [9:0] | R/W | RAM address of the first column of A, row of B, column of C. Reset value 0. |
| 7 / 8 / 9 | STRIDE_A / STRIDE_B / STRIDE_C | [7:0] | R/W | Address step between columns of A, rows of B, columns of C. Reset value 1. |

Unused bits and unmapped indices read as 0. The testbench writes the addresses and strides, writes START, polls DONE (`rdata[15]`), then reads FLAGS. Pass the test name after the make target.

```bash
make DESIGN=apb run exception    # compile and simulate one test
make DESIGN=apb waves exception  # simulate and open the waveform in Verdi
make DESIGN=apb run_all          # run both tests and print a PASS/FAIL summary
```

| Test | What it checks |
|---|---|
| `ones` | A and B all 1.0 placed at nonzero addresses with strides 1, 2 and 3, so every element of C is 8.0 (`0x60`) and FLAGS is `00000`. |
| `exception` | A and B all 1.0 except A[0][0] = B[0][0] = 8.0, at the same addresses and strides. 8.0 x 8.0 overflows FP8, so C[0][0] is +infinity (`0x70`), the rest of row 0 and column 0 is 15.0 (`0x6E`), and FLAGS reads `10001` (Overflow, Inexact). |

Each test checks all 64 elements of C against expected values worked out by hand, and the FLAGS value read over APB against the expected flags. If no test is named, `exception` is used.

### UVM debugging

Run `make uvm_debug` for all seven diagnostics. To inspect one at a time, pass its arguments to `make uvm`, for example `make uvm UVM_ARGS='+UVM_PHASE_TRACE'`. After compiling, you can also rerun `build/uvm/simv` with the same arguments.

| Diagnostic | Simulator arguments |
|---|---|
| Print the complete UVM topology after elaboration | `+MATMUL_PRINT_TOPOLOGY` |
| Trace configuration and resource database accesses | `+UVM_CONFIG_DB_TRACE +UVM_RESOURCE_DB_TRACE` |
| Print the environment component using `env.print()` | `+MATMUL_PRINT_ENV` |
| Print the sequence object with its addresses, strides, and poll limit using `seq.print()` | `+MATMUL_PRINT_SEQ` |
| Trace phase objections | `+UVM_OBJECTION_TRACE` |
| Trace phase execution | `+UVM_PHASE_TRACE` |
| Enable high verbosity, including the sequence start message | `+UVM_VERBOSITY=UVM_HIGH` |

## Synthesis

`make synth` targets the 8x8 array and its sequencing logic.

```bash
export PDK_DIR=/path/to/FreePDK45   # usually set by the course environment
make synth                         # 1000 MHz target
CLK_MHZ=500 make synth             # use a different target clock
```

## Output files

Paths are relative to the repository root.

| Command | Log | Other outputs |
|---|---|---|
| `make run <test>` / `make waves <test>` | `build/ram/<test>_simulation.log` | `make waves` writes `build/ram/<test>_fp8.fsdb` |
| `make DESIGN=apb run <test>` / `make DESIGN=apb waves <test>` | `build/apb/<test>_simulation.log` | `make waves` writes `build/apb/<test>_apb.fsdb` |
| `make synth` | `synth/synth.log` | Reports in `synth/reports/` and a netlist at `synth/matmul_8x8_systolic.ddc` |

`make clean` removes the simulation build directories and synthesis scratch files. It keeps the synthesis reports, netlist, and exported constraints.



## Lab 6 Part 3 — Checker/Assertion Reuse

Part 3 extends the existing Part 2 UVM testbench with SystemVerilog
assertions, checker reuse, fault injection, and waveform generation.
The original DUT RTL, UVM agents, and reference model remain unchanged.

### Files Added/Modified

| File | Description |
|---|---|
| `rtl/assertions/matmul_assertions.sv` | Four top-level assertions checking output write validity, address progression, DONE pulse duration, and completion timing. |
| `rtl/assertions/pe_assertions.sv` | Four PE-level assertions checking operand propagation and reset behavior. Bound to all 64 processing elements. |
| `tb/uvm/mem_uvm_tb.sv` | Added conditional fault injection using force/release and VCD waveform dumping. |
| `Makefile` | Added Part 3 simulation, assertion checking, and Surfer targets. |

### Top-Level Assertions

- `C_WRITE_ACTIVE`: Checks that matrix C writes occur only during an active multiplication.
- `C_ADDR_STRIDE`: Checks output addresses against the configured base address and stride.
- `DONE_PULSE`: Checks that the internal DONE signal is asserted for only one clock cycle.
- `DONE_WRITE_COUNT`: Checks that DONE occurs immediately after the eighth accepted output column write.

### PE-Level Assertions

- `PE_A_FORWARD`: Checks registered propagation of operand A.
- `PE_B_FORWARD`: Checks registered propagation of operand B.
- `PE_FORWARD_RESET`: Checks that reset clears both operand forwarding registers.
- `PE_ACC_RESET`: Checks that reset clears the accumulator output.

The SystemVerilog `bind` keyword reuses the PE checker across all four
4x4 systolic tiles, resulting in 64 checker instances and 256 PE-level
assertion instances.

### Running Part 3

On Apporto, from the repository root in Bash:

```bash
source UVM/enable_surfer_verilator.sh

# Normal assertion-enabled simulation
make part3 SEED=33

# Intentional fault injection
make part3_inject SEED=33

# View normal simulation waveform
make surfer

# View fault injection waveform
make surfer WAVE=build/part3/part3_inject.vcd
```

Part 3 uses Verilator with assertions and waveform tracing enabled
(--assert --trace --trace-depth 4). All simulation artifacts are
generated in build/part3, separately from the Part 2 build directory.

### Simulation Results

Validated on Apporto using Verilator 5.054, Surfer 0.7.0,
and GCC 14.2.1 with seed 33.

- All 64 matrix C elements matched the reference model.
- All 64 PE checker instances were successfully instantiated.
- No assertion failures occurred during the normal simulation.
- Both simulations reported zero UVM errors and zero UVM fatals.
- During fault injection, c_data_available was forced high at 80 ns
  while the DUT was idle.
- C_WRITE_ACTIVE detected the intentional violation at 90 ns.
- The signal was released at 100 ns, and the matrix computation
  subsequently completed successfully.

### Generated Files

| File | Description |
|---|---|
| `build/part3/part3.log` | Normal simulation log and PE binding information. |
| `build/part3/part3.vcd` | Normal simulation waveform. |
| `build/part3/part3_inject.log` | Intentional assertion failure and recovery log. |
| `build/part3/part3_inject.vcd` | Fault injection waveform. |
