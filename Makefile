SHELL       = /bin/bash
.SHELLFLAGS = -o pipefail -c
.DEFAULT_GOAL := all

# Tools
VCS       ?= vcs
VERDI     ?= verdi
VERILATOR ?= verilator
SURFER    ?= surfer
DC        ?= dc_shell-t

VCS_FLAGS       = -sverilog -full64 -kdb -debug_access+all
VERILATOR_FLAGS = --binary --timing -j 4 -Wno-fatal \
                  -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-NONSTD -Wno-TIMESCALEMOD

# Common options and sources
DESIGN ?= ram
SEED   ?= 1
UVM_ARGS ?=

BUILD_ROOT = build
UVM_DIR    = UVM
UVM_PKG    = $(UVM_DIR)/uvm_pkg_all_v2020_3_1_nodpi.svh
DEFINES    = +define+MATMUL_8X8

# Compile the package first, and the APB register macros before their users.
ARRAY_RTL = rtl/matmul_pkg.sv \
            rtl/fp8/FP8_AddSub.sv \
            rtl/fp8/FP8_Mult.sv \
            rtl/array/matmul.sv \
            rtl/array/matmul_8x8.sv
RAM_RTL     = $(ARRAY_RTL) rtl/top/matmul_with_ram.sv
EXT_MEM_RTL = $(ARRAY_RTL) rtl/apb_slave.sv rtl/top/matmul_ext_mem.sv
APB_RTL     = $(RAM_RTL) rtl/apb_slave.sv rtl/top/matmul_with_apb.sv

VIP_SRC = apb_vip-master/src
UVM_VIP_SRCS = $(VIP_SRC)/common/apb_if.sv \
               $(VIP_SRC)/common/apb_common_pkg.sv \
               $(VIP_SRC)/master/apb_master_pkg.sv
APB_UVM_TB_SRCS = tb/uvm/apb_env_pkg.sv tb/uvm/apb_uvm_tb.sv
MEM_UVM_DIR  = tb/uvm/mem
MEM_UVM_SRCS = $(MEM_UVM_DIR)/mem_if.sv $(MEM_UVM_DIR)/mem_pkg.sv
MEM_EXT_TB_SRCS = tb/uvm/apb_env_pkg.sv $(MEM_UVM_SRCS) \
                  tb/uvm/mem_env_pkg.sv tb/uvm/mem_test_pkg.sv tb/uvm/mem_uvm_tb.sv

# Start/done and APB test selection
ifeq ($(DESIGN),ram)
RTL          = $(RAM_RTL)
TOP          = matmul_tb
TB           = tb/matmul_with_ram_tb.v
TESTS        = ones random
DEFAULT_TEST = ones
FSDB_SUFFIX  = fp8
RUN_FLAGS    = +SEED=$(SEED)
else ifeq ($(DESIGN),apb)
RTL          = $(APB_RTL)
TOP          = matmul_apb_tb
TB           = tb/matmul_apb_tb.v
TESTS        = ones exception
DEFAULT_TEST = exception
FSDB_SUFFIX  = apb
else
$(error Unknown DESIGN '$(DESIGN)'. Choose ram or apb)
endif

ACTIONS = all compile run waves run_all \
          uvm uvm_debug uvm_verilator uvm_verilator_debug \
          lint_ext_mem mem_agent_test ext_mem_test \
          assertion_build assertion_test tile_bind_test fault_inject surfer \
          synth clean
TEST    = $(or $(filter $(TESTS),$(MAKECMDGOALS)),$(DEFAULT_TEST))
UNKNOWN = $(filter-out $(ACTIONS) $(TESTS),$(MAKECMDGOALS))

ifneq ($(UNKNOWN),)
$(error Unknown target or test '$(UNKNOWN)'. Tests for DESIGN=$(DESIGN): $(TESTS))
endif
ifneq ($(words $(TEST)),1)
$(error Choose one test for DESIGN=$(DESIGN): $(TESTS))
endif

.PHONY: $(ACTIONS) $(TESTS)

all: compile

# VCS start/done and APB simulations
# Run VCS from the build directory so it keeps its scratch files there.
BUILD_DIR = $(BUILD_ROOT)/$(DESIGN)
SOURCES   = $(addprefix ../../,$(RTL) $(TB))
INCDIR    = +incdir+../../tb/include
VCS_ARGS  = $(VCS_FLAGS) $(INCDIR) $(DEFINES) -top $(TOP)
LOG       = $(TEST)_simulation.log
FSDB      = $(TEST)_$(FSDB_SUFFIX).fsdb

$(BUILD_DIR):
	mkdir -p $@

compile: | $(BUILD_DIR)
	cd $(BUILD_DIR) && $(VCS) $(VCS_ARGS) $(SOURCES) -o simv

run: compile
	cd $(BUILD_DIR) && ./simv -exitstatus +TEST=$(TEST) $(RUN_FLAGS) 2>&1 | tee $(LOG)

waves: | $(BUILD_DIR)
	cd $(BUILD_DIR) && $(VCS) $(VCS_ARGS) +define+FSDB_DUMP $(SOURCES) -o simv_waves
	cd $(BUILD_DIR) && ./simv_waves -exitstatus +TEST=$(TEST) $(RUN_FLAGS) 2>&1 | tee $(LOG)
	cd $(BUILD_DIR) && $(VERDI) -dbdir simv_waves.daidir -ssf $(FSDB) &

run_all: compile
	@cd $(BUILD_DIR) || exit 1; \
	status=0; \
	for test in $(TESTS); do \
	  log="$${test}_simulation.log"; \
	  if ./simv -exitstatus +TEST=$$test $(RUN_FLAGS) > "$$log" 2>&1 && grep -q '^PASS' "$$log"; then \
	    echo "PASS  $$test"; \
	  else \
	    echo "FAIL  $$test  (see $(BUILD_DIR)/$$log)"; status=1; \
	  fi; \
	done; \
	exit $$status

# ----------------------------------------------------------------------
# Part 1 — APB UVM agent and sequence
# ----------------------------------------------------------------------
UVM_BUILD_DIR            = $(BUILD_ROOT)/uvm
UVM_VERILATOR_BUILD_DIR  = $(BUILD_ROOT)/uvm_verilator
UVM_DEBUG_ARGS = +MATMUL_PRINT_TOPOLOGY +UVM_CONFIG_DB_TRACE +UVM_RESOURCE_DB_TRACE \
                 +MATMUL_PRINT_ENV +MATMUL_PRINT_SEQ +UVM_OBJECTION_TRACE \
                 +UVM_PHASE_TRACE +UVM_VERBOSITY=UVM_HIGH

uvm_debug: UVM_ARGS = $(UVM_DEBUG_ARGS)
uvm_debug: uvm

uvm:
	mkdir -p $(UVM_BUILD_DIR)
	cd $(UVM_BUILD_DIR) && $(VCS) $(VCS_FLAGS) -ntb_opts uvm-1.2 $(DEFINES) \
	    +incdir+../../$(VIP_SRC)/common +incdir+../../$(VIP_SRC)/master +incdir+../../tb/uvm \
	    $(addprefix ../../,$(APB_RTL) $(UVM_VIP_SRCS) $(APB_UVM_TB_SRCS)) \
	    -top apb_uvm_tb -o simv
	cd $(UVM_BUILD_DIR) && ./simv -exitstatus $(UVM_ARGS)

uvm_verilator_debug: UVM_ARGS = $(UVM_DEBUG_ARGS)
uvm_verilator_debug: uvm_verilator

uvm_verilator:
	mkdir -p $(UVM_VERILATOR_BUILD_DIR)
	$(VERILATOR) $(VERILATOR_FLAGS) $(DEFINES) \
	    +incdir+$(UVM_DIR) \
	    +incdir+$(VIP_SRC)/common +incdir+$(VIP_SRC)/master +incdir+tb/uvm \
	    $(UVM_PKG) $(APB_RTL) $(UVM_VIP_SRCS) $(APB_UVM_TB_SRCS) \
	    --top-module apb_uvm_tb -Mdir $(UVM_VERILATOR_BUILD_DIR)
	./$(UVM_VERILATOR_BUILD_DIR)/Vapb_uvm_tb $(UVM_ARGS)

# ----------------------------------------------------------------------
# Part 2 — External-memory DUT and memory agents
# ----------------------------------------------------------------------
EXT_MEM_BUILD_DIR   = $(BUILD_ROOT)/ext_mem_test
MEM_AGENT_BUILD_DIR = $(BUILD_ROOT)/mem_agent_test

lint_ext_mem:
	$(VERILATOR) --lint-only -Wno-fatal --top-module matmul_ext_mem $(EXT_MEM_RTL)

mem_agent_test:
	mkdir -p $(MEM_AGENT_BUILD_DIR)
	$(VERILATOR) $(VERILATOR_FLAGS) +incdir+$(UVM_DIR) +incdir+$(MEM_UVM_DIR) \
	    $(UVM_PKG) rtl/matmul_pkg.sv $(MEM_UVM_SRCS) \
	    tb/mem_agent_tb.sv --top-module mem_agent_tb -Mdir $(MEM_AGENT_BUILD_DIR)
	./$(MEM_AGENT_BUILD_DIR)/Vmem_agent_tb | tee $(MEM_AGENT_BUILD_DIR)/simulation.log
	@grep -q '\[MEM_PASS\] Banked reads' $(MEM_AGENT_BUILD_DIR)/simulation.log
	@grep -Eq '^UVM_ERROR *: *0$$' $(MEM_AGENT_BUILD_DIR)/simulation.log && \
	 grep -Eq '^UVM_FATAL *: *0$$' $(MEM_AGENT_BUILD_DIR)/simulation.log

ext_mem_test:
	mkdir -p $(EXT_MEM_BUILD_DIR)
	$(VERILATOR) $(VERILATOR_FLAGS) $(DEFINES) +incdir+$(UVM_DIR) +incdir+tb/include \
	    +incdir+$(VIP_SRC)/common +incdir+$(VIP_SRC)/master +incdir+tb/uvm +incdir+$(MEM_UVM_DIR) \
	    $(UVM_PKG) $(EXT_MEM_RTL) $(UVM_VIP_SRCS) $(MEM_EXT_TB_SRCS) \
	    --top-module mem_uvm_tb -Mdir $(EXT_MEM_BUILD_DIR)
	cd $(EXT_MEM_BUILD_DIR) && ./Vmem_uvm_tb +verilator+seed+$(SEED) $(UVM_ARGS) | tee simulation.log
	@grep -q '\[MATRIX_PASS\] All 64 matrix C elements matched' $(EXT_MEM_BUILD_DIR)/simulation.log
	@grep -Eq '^UVM_ERROR *: *0$$' $(EXT_MEM_BUILD_DIR)/simulation.log && \
	 grep -Eq '^UVM_FATAL *: *0$$' $(EXT_MEM_BUILD_DIR)/simulation.log

# ----------------------------------------------------------------------
# Part 3 — Checker reuse, assertions, and fault injection
# ----------------------------------------------------------------------
ASSERTION_BUILD_DIR = $(BUILD_ROOT)/assertion_test
ASSERT_SRCS = rtl/assertions/matmul_assertions.sv rtl/assertions/pe_assertions.sv
WAVE ?= $(ASSERTION_BUILD_DIR)/assertion_test.vcd

tile_bind_test:
	mkdir -p $(ASSERTION_BUILD_DIR)/tile
	$(VERILATOR) $(VERILATOR_FLAGS) --assert $(ARRAY_RTL) rtl/assertions/pe_assertions.sv \
	    --top-module matmul_4x4_systolic -Mdir $(ASSERTION_BUILD_DIR)/tile
	cd $(ASSERTION_BUILD_DIR)/tile && ./Vmatmul_4x4_systolic +PRINT_PE_BINDS | tee tile_bind.log
	@test "$$(grep '^\[PE_BIND\]' $(ASSERTION_BUILD_DIR)/tile/tile_bind.log | sort -u | wc -l)" -eq 16
	@echo "[TILE_BIND_PASS] 16 distinct PE checker instances in one 4x4 tile"

assertion_build:
	mkdir -p $(ASSERTION_BUILD_DIR)
	$(VERILATOR) $(VERILATOR_FLAGS) --assert --trace --trace-depth 4 $(DEFINES) +define+INJECTION \
	    +incdir+$(UVM_DIR) +incdir+tb/include \
	    +incdir+$(VIP_SRC)/common +incdir+$(VIP_SRC)/master +incdir+tb/uvm +incdir+$(MEM_UVM_DIR) \
	    $(UVM_PKG) $(EXT_MEM_RTL) $(UVM_VIP_SRCS) $(MEM_EXT_TB_SRCS) $(ASSERT_SRCS) \
	    --top-module mem_uvm_tb -Mdir $(ASSERTION_BUILD_DIR)

assertion_test: assertion_build
	cd $(ASSERTION_BUILD_DIR) && ./Vmem_uvm_tb +verilator+seed+$(SEED) +PRINT_PE_BINDS $(UVM_ARGS) 2>&1 | tee assertion_test.log
	@grep -q '\[MATRIX_PASS\] All 64 matrix C elements matched' $(ASSERTION_BUILD_DIR)/assertion_test.log
	@grep -Eq '^UVM_ERROR *: *0$$' $(ASSERTION_BUILD_DIR)/assertion_test.log && grep -Eq '^UVM_FATAL *: *0$$' $(ASSERTION_BUILD_DIR)/assertion_test.log
	@! grep -q '\[ASSERT_FAIL' $(ASSERTION_BUILD_DIR)/assertion_test.log
	@test "$$(grep -c '^\[PE_BIND\]' $(ASSERTION_BUILD_DIR)/assertion_test.log)" -eq 64
	@test -s $(ASSERTION_BUILD_DIR)/assertion_test.vcd
	@echo "[ASSERTION_PASS] Matrix matched; no assertion failures; 64 PE checker instances"

fault_inject: assertion_build
	cd $(ASSERTION_BUILD_DIR) && ./Vmem_uvm_tb +verilator+seed+$(SEED) +INJECT_ERROR $(UVM_ARGS) 2>&1 | tee fault_inject.log
	@test "$$(grep -c '^\[ASSERT_FAIL_EXPECTED\] C_WRITE_ACTIVE' $(ASSERTION_BUILD_DIR)/fault_inject.log)" -eq 1
	@awk '/^\[INJECT_BEGIN\]/{begin=NR} /^\[ASSERT_FAIL_EXPECTED\] C_WRITE_ACTIVE/{fail=NR} /^\[INJECT_RELEASE\]/{released=NR} END{exit !(begin && begin < fail && fail < released)}' $(ASSERTION_BUILD_DIR)/fault_inject.log
	@! grep -q '\[ASSERT_FAIL\]' $(ASSERTION_BUILD_DIR)/fault_inject.log
	@grep -q '\[MATRIX_PASS\] All 64 matrix C elements matched' $(ASSERTION_BUILD_DIR)/fault_inject.log
	@grep -Eq '^UVM_ERROR *: *0$$' $(ASSERTION_BUILD_DIR)/fault_inject.log && grep -Eq '^UVM_FATAL *: *0$$' $(ASSERTION_BUILD_DIR)/fault_inject.log
	@test -s $(ASSERTION_BUILD_DIR)/fault_inject.vcd
	@echo "[INJECT_PASS] Expected assertion failure detected; force released; matrix matched"

surfer:
	@test -s "$(WAVE)" || { echo "Missing waveform $(WAVE); run make assertion_test or make fault_inject first"; exit 1; }
	$(SURFER) "$(WAVE)"

# ----------------------------------------------------------------------
# Synthesis and maintenance
# ----------------------------------------------------------------------
synth:
	@test -n "$$PDK_DIR" || { echo "Set PDK_DIR to the FreePDK 45nm install (see synth/run_dc.tcl)"; exit 1; }
	cd synth && $(DC) -f run_dc.tcl 2>&1 | tee synth.log

# A test name selects the case. On its own it compiles the selected design.
$(TESTS): $(if $(filter $(ACTIONS),$(MAKECMDGOALS)),,compile)
	@:

# Remove simulation and synthesis scratch files. Keep synthesis results.
clean:
	rm -rf $(BUILD_ROOT)/ram $(BUILD_ROOT)/apb $(UVM_BUILD_DIR) $(UVM_VERILATOR_BUILD_DIR) \
	       $(MEM_AGENT_BUILD_DIR) $(EXT_MEM_BUILD_DIR) $(ASSERTION_BUILD_DIR) \
	       synth/synth.log synth/command.log synth/filenames.log synth/default.svf synth/WORK synth/alib-*
