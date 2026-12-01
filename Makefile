SHELL       = /bin/bash
.SHELLFLAGS = -o pipefail -c

VCS       = vcs
VCS_FLAGS = -sverilog -full64 -kdb -debug_access+all
DC        = dc_shell-t
DESIGN   ?= ram
SEED     ?= 1

# Compile the package first, and the APB register macros before their users.
RTL = rtl/matmul_pkg.sv \
      rtl/fp8/FP8_AddSub.sv \
      rtl/fp8/FP8_Mult.sv \
      rtl/array/matmul.sv \
      rtl/array/matmul_8x8.sv \
      rtl/top/matmul_with_ram.sv

ifeq ($(DESIGN),ram)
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
RTL         += rtl/apb_slave.sv rtl/top/matmul_with_apb.sv
else
$(error Unknown DESIGN '$(DESIGN)'. Choose ram or apb)
endif

ACTIONS = all compile run waves run_all synth clean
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

synth:
	@test -n "$$PDK_DIR" || { echo "Set PDK_DIR to the FreePDK 45nm install (see synth/run_dc.tcl)"; exit 1; }
	cd synth && $(DC) -f run_dc.tcl 2>&1 | tee synth.log

# A test name selects the case. On its own it compiles the selected design.
$(TESTS): $(if $(filter $(ACTIONS),$(MAKECMDGOALS)),,compile)
	@:

# Remove simulation and synthesis scratch files. Keep synthesis results.
clean:
	rm -rf build/ram build/apb synth/synth.log synth/command.log \
	       synth/filenames.log synth/default.svf synth/WORK synth/alib-*
