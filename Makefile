SHELL       = /bin/bash
.SHELLFLAGS = -o pipefail -c

VCS             = vcs
VCS_FLAGS       = -sverilog -full64 -kdb -debug_access+all
VERILATOR      ?= verilator
SURFER         ?= surfer
VERILATOR_FLAGS = --binary --timing -j 4 -Wno-fatal \
                  -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-NONSTD -Wno-TIMESCALEMOD
DC              = dc_shell-t
DESIGN         ?= ram
SEED           ?= 1
UVM_ARGS       ?=
UVM_DIR         = UVM
UVM_PKG         = $(UVM_DIR)/uvm_pkg_all_v2020_3_1_nodpi.svh

# Compile the package first, and the APB register macros before their users.
ARRAY_RTL = rtl/matmul_pkg.sv \
      rtl/fp8/FP8_AddSub.sv \
      rtl/fp8/FP8_Mult.sv \
      rtl/array/matmul.sv \
      rtl/array/matmul_8x8.sv
RAM_RTL      = $(ARRAY_RTL) rtl/top/matmul_with_ram.sv
EXT_MEM_RTL  = $(ARRAY_RTL) rtl/apb_slave.sv rtl/top/matmul_ext_mem.sv
APB_RTL      = $(RAM_RTL) rtl/apb_slave.sv rtl/top/matmul_with_apb.sv
VIP_SRC      = apb_vip-master/src
UVM_VIP_SRCS = $(VIP_SRC)/common/apb_if.sv \
               $(VIP_SRC)/common/apb_common_pkg.sv \
               $(VIP_SRC)/master/apb_master_pkg.sv
APB_UVM_TB_SRCS = tb/uvm/apb_env_pkg.sv tb/uvm/apb_uvm_tb.sv
MEM_UVM_DIR  = tb/uvm/mem
MEM_UVM_SRCS = $(MEM_UVM_DIR)/mem_if.sv $(MEM_UVM_DIR)/mem_pkg.sv
MEM_EXT_TB_SRCS = tb/uvm/apb_env_pkg.sv $(MEM_UVM_SRCS) \
                  tb/uvm/mem_env_pkg.sv tb/uvm/mem_test_pkg.sv tb/uvm/mem_uvm_tb.sv

ifeq ($(DESIGN),ram)
RTL          = $(RAM_RTL)
TOP          = matmul_tb
TB           = tb/matmul_with_ram_tb.v
TESTS        = ones random
DEFAULT_TEST = ones
FSDB_SUFFIX  = fp8
RUN_FLAGS    = +SEED=$(SEED)
else ifeq ($(DESIGN),apb)
TOP          = matmul_apb_tb
TB           = tb/matmul_apb_tb.v
TESTS        = ones exception
DEFAULT_TEST = exception
FSDB_SUFFIX  = apb
RTL          = $(APB_RTL)
else
$(error Unknown DESIGN '$(DESIGN)'. Choose ram or apb)
endif

ACTIONS = all compile run waves run_all uvm uvm_debug uvm_verilator uvm_verilator_debug lint_ext_mem mem_agent_test ext_mem_test part3_build part3 part3_inject surfer synth clean
TEST    = $(or $(filter $(TESTS),$(MAKECMDGOALS)),$(DEFAULT_TEST))
UNKNOWN = $(filter-out $(ACTIONS) $(TESTS),$(MAKECMDGOALS))

ifneq ($(UNKNOWN),)
$(error Unknown target or test '$(UNKNOWN)'. Tests for DESIGN=$(DESIGN): $(TESTS))
endif
ifneq ($(words $(TEST)),1)
$(error Choose one test for DESIGN=$(DESIGN): $(TESTS))
endif

# Run VCS from the build directory so it keeps its scratch files there.
BUILD_DIR = build/$(DESIGN)
SOURCES   = $(addprefix ../../,$(RTL) $(TB))
INCDIR    = +incdir+../../tb/include
DEFINES   = +define+MATMUL_8X8
VCS_ARGS  = $(VCS_FLAGS) $(INCDIR) $(DEFINES) -top $(TOP)
LOG       = $(TEST)_simulation.log
FSDB      = $(TEST)_$(FSDB_SUFFIX).fsdb

.PHONY: $(ACTIONS) $(TESTS)

all: compile

$(BUILD_DIR):
	mkdir -p $@

compile: | $(BUILD_DIR)
	cd $(BUILD_DIR) && $(VCS) $(VCS_ARGS) $(SOURCES) -o simv

run: compile
	cd $(BUILD_DIR) && ./simv -exitstatus +TEST=$(TEST) $(RUN_FLAGS) 2>&1 | tee $(LOG)

waves: | $(BUILD_DIR)
	cd $(BUILD_DIR) && $(VCS) $(VCS_ARGS) +define+FSDB_DUMP $(SOURCES) -o simv_waves
	cd $(BUILD_DIR) && ./simv_waves -exitstatus +TEST=$(TEST) $(RUN_FLAGS) 2>&1 | tee $(LOG)
	cd $(BUILD_DIR) && verdi -dbdir simv_waves.daidir -ssf $(FSDB) &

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

UVM_DEBUG_ARGS = +MATMUL_PRINT_TOPOLOGY +UVM_CONFIG_DB_TRACE +UVM_RESOURCE_DB_TRACE \
                 +MATMUL_PRINT_ENV +MATMUL_PRINT_SEQ +UVM_OBJECTION_TRACE \
                 +UVM_PHASE_TRACE +UVM_VERBOSITY=UVM_HIGH

uvm_debug: UVM_ARGS = $(UVM_DEBUG_ARGS)
uvm_debug: uvm

uvm:
	mkdir -p build/uvm
	cd build/uvm && $(VCS) $(VCS_FLAGS) -ntb_opts uvm-1.2 $(DEFINES) \
	    +incdir+../../$(VIP_SRC)/common +incdir+../../$(VIP_SRC)/master +incdir+../../tb/uvm \
	    $(addprefix ../../,$(APB_RTL) $(UVM_VIP_SRCS) $(APB_UVM_TB_SRCS)) \
	    -top apb_uvm_tb -o simv
	cd build/uvm && ./simv -exitstatus $(UVM_ARGS)

uvm_verilator_debug: UVM_ARGS = $(UVM_DEBUG_ARGS)
uvm_verilator_debug: uvm_verilator

uvm_verilator:
	mkdir -p build/uvm_verilator
	$(VERILATOR) $(VERILATOR_FLAGS) $(DEFINES) \
	    +incdir+$(UVM_DIR) \
	    +incdir+$(VIP_SRC)/common +incdir+$(VIP_SRC)/master +incdir+tb/uvm \
	    $(UVM_PKG) $(APB_RTL) $(UVM_VIP_SRCS) $(APB_UVM_TB_SRCS) \
	    --top-module apb_uvm_tb -Mdir build/uvm_verilator
	./build/uvm_verilator/Vapb_uvm_tb $(UVM_ARGS)

lint_ext_mem:
	$(VERILATOR) --lint-only -Wno-fatal --top-module matmul_ext_mem $(EXT_MEM_RTL)

ext_mem_test:
	mkdir -p build/ext_mem_test
	$(VERILATOR) $(VERILATOR_FLAGS) $(DEFINES) +incdir+$(UVM_DIR) +incdir+tb/include \
	    +incdir+$(VIP_SRC)/common +incdir+$(VIP_SRC)/master +incdir+tb/uvm +incdir+$(MEM_UVM_DIR) \
	    $(UVM_PKG) $(EXT_MEM_RTL) $(UVM_VIP_SRCS) $(MEM_EXT_TB_SRCS) \
	    --top-module mem_uvm_tb -Mdir build/ext_mem_test
	cd build/ext_mem_test && ./Vmem_uvm_tb +verilator+seed+$(SEED) $(UVM_ARGS) | tee simulation.log
	@grep -q '\[MATRIX_PASS\] All 64 matrix C elements matched' build/ext_mem_test/simulation.log
	@grep -Eq '^UVM_ERROR *: *0$$' build/ext_mem_test/simulation.log && \
	 grep -Eq '^UVM_FATAL *: *0$$' build/ext_mem_test/simulation.log

# Part 3: use the same four-agent environment; add only bound assertions,
# optional fault injection, and waveform tracing. Separate build directory
# preserves the original Part 2 target and logs.
PART3_DIR = build/part3
PART3_ASSERT_SRCS = rtl/assertions/matmul_assertions.sv rtl/assertions/pe_assertions.sv
WAVE ?= $(PART3_DIR)/part3.vcd

part3_build:
	mkdir -p $(PART3_DIR)
	$(VERILATOR) $(VERILATOR_FLAGS) --assert --trace --trace-depth 4 $(DEFINES) +define+LAB6_PART3 \
	    +incdir+$(UVM_DIR) +incdir+tb/include \
	    +incdir+$(VIP_SRC)/common +incdir+$(VIP_SRC)/master +incdir+tb/uvm +incdir+$(MEM_UVM_DIR) \
	    $(UVM_PKG) $(EXT_MEM_RTL) $(UVM_VIP_SRCS) $(MEM_EXT_TB_SRCS) $(PART3_ASSERT_SRCS) \
	    --top-module mem_uvm_tb -Mdir $(PART3_DIR)

part3: part3_build
	cd $(PART3_DIR) && ./Vmem_uvm_tb +verilator+seed+$(SEED) +PRINT_PE_BINDS $(UVM_ARGS) 2>&1 | tee part3.log
	@grep -q '\[MATRIX_PASS\] All 64 matrix C elements matched' $(PART3_DIR)/part3.log
	@grep -Eq '^UVM_ERROR *: *0$$' $(PART3_DIR)/part3.log && grep -Eq '^UVM_FATAL *: *0$$' $(PART3_DIR)/part3.log
	@! grep -q '\[ASSERT_FAIL' $(PART3_DIR)/part3.log
	@test "$$(grep -c '^\[PE_BIND\]' $(PART3_DIR)/part3.log)" -eq 64
	@test -s $(PART3_DIR)/part3.vcd
	@echo "[PART3_PASS] Matrix matched; no assertion failures; 64 PE checker instances"

part3_inject: part3_build
	cd $(PART3_DIR) && ./Vmem_uvm_tb +verilator+seed+$(SEED) +INJECT_ERROR $(UVM_ARGS) 2>&1 | tee part3_inject.log
	@test "$$(grep -c '^\[ASSERT_FAIL_EXPECTED\] C_WRITE_ACTIVE' $(PART3_DIR)/part3_inject.log)" -eq 1
	@awk '/^\[INJECT_BEGIN\]/{begin=NR} /^\[ASSERT_FAIL_EXPECTED\] C_WRITE_ACTIVE/{fail=NR} /^\[INJECT_RELEASE\]/{released=NR} END{exit !(begin && begin < fail && fail < released)}' $(PART3_DIR)/part3_inject.log
	@! grep -q '\[ASSERT_FAIL\]' $(PART3_DIR)/part3_inject.log
	@grep -q '\[MATRIX_PASS\] All 64 matrix C elements matched' $(PART3_DIR)/part3_inject.log
	@grep -Eq '^UVM_ERROR *: *0$$' $(PART3_DIR)/part3_inject.log && grep -Eq '^UVM_FATAL *: *0$$' $(PART3_DIR)/part3_inject.log
	@test -s $(PART3_DIR)/part3_inject.vcd
	@echo "[PART3_INJECT_PASS] Expected assertion failure detected; force released; matrix matched"

surfer:
	@test -s "$(WAVE)" || { echo "Missing waveform $(WAVE); run make part3 or make part3_inject first"; exit 1; }
	$(SURFER) "$(WAVE)"

mem_agent_test:
	mkdir -p build/mem_agent_test
	$(VERILATOR) $(VERILATOR_FLAGS) +incdir+$(UVM_DIR) +incdir+$(MEM_UVM_DIR) \
	    $(UVM_PKG) rtl/matmul_pkg.sv $(MEM_UVM_SRCS) \
	    tb/mem_agent_tb.sv --top-module mem_agent_tb -Mdir build/mem_agent_test
	./build/mem_agent_test/Vmem_agent_tb | tee build/mem_agent_test/simulation.log
	@grep -q '\[MEM_PASS\] Banked reads' build/mem_agent_test/simulation.log
	@grep -Eq '^UVM_ERROR *: *0$$' build/mem_agent_test/simulation.log && \
	 grep -Eq '^UVM_FATAL *: *0$$' build/mem_agent_test/simulation.log

synth:
	@test -n "$$PDK_DIR" || { echo "Set PDK_DIR to the FreePDK 45nm install (see synth/run_dc.tcl)"; exit 1; }
	cd synth && $(DC) -f run_dc.tcl 2>&1 | tee synth.log

# A test name selects the case. On its own it compiles the selected design.
$(TESTS): $(if $(filter $(ACTIONS),$(MAKECMDGOALS)),,compile)
	@:

# Remove simulation and synthesis scratch files. Keep synthesis results.
clean:
	rm -rf build/ram build/apb build/uvm build/uvm_verilator build/mem_agent_test build/ext_mem_test build/part3 synth/synth.log synth/command.log \
	       synth/filenames.log synth/default.svf synth/WORK synth/alib-*
