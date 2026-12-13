# Run from Viterbi/sim. GNU Make or mingw32-make.
.DEFAULT_GOAL := sim
.NOTPARALLEL:
VSIM ?= vsim
SEED ?= 12345
RUN  ?= 0
ifneq ($(filter gui,$(MAKECMDGOALS)),)
SUITE ?= top
else
SUITE ?= all
endif
RTL_ROOT ?= $(CURDIR)/..
TB_DIR   ?= $(RTL_ROOT)/tb/tb_ver1
GOLDEN_DIR ?= $(RTL_ROOT)/tb/golden_inout
GOLDEN_INPUT ?= $(GOLDEN_DIR)/input.txt
GOLDEN_OUTPUT ?= $(GOLDEN_DIR)/output.txt
SIM_DIR_TCL  := $(subst \,/,$(CURDIR))
RTL_ROOT_TCL := $(subst \,/,$(RTL_ROOT))
TB_DIR_TCL   := $(subst \,/,$(TB_DIR))
GOLDEN_INPUT_TCL := $(subst \,/,$(GOLDEN_INPUT))
GOLDEN_OUTPUT_TCL := $(subst \,/,$(GOLDEN_OUTPUT))

ifeq ($(OS),Windows_NT)
SHELL := cmd.exe
.SHELLFLAGS := /D /C
endif

.PHONY: sim gui compile clean help run all bmu acs acsu best top golden
all: SUITE = all
bmu: SUITE = bmu
acs: SUITE = acs
acsu: SUITE = acsu
best: SUITE = best
top: SUITE = top
golden: SUITE = golden

# GUI omits -c. Existing short names remain console aliases.
sim gui compile run all bmu acs acsu best top golden:
	"$(VSIM)" $(if $(filter gui,$@),,-c) -do "set MODE {$(if $(filter gui compile,$@),$@,sim)}; set RUN {$(RUN)}; set env(VITERBI_SIM) {$(SIM_DIR_TCL)}; set env(VITERBI_ROOT) {$(RTL_ROOT_TCL)}; set env(VITERBI_TB) {$(TB_DIR_TCL)}; set GOLDEN_INPUT {$(GOLDEN_INPUT_TCL)}; set GOLDEN_OUTPUT {$(GOLDEN_OUTPUT_TCL)}; set SUITE {$(SUITE)}; set SEED {$(SEED)}; do {$(SIM_DIR_TCL)/run.do}"

ifeq ($(OS),Windows_NT)
clean:
	powershell.exe -NoProfile -NonInteractive -Command "$$ErrorActionPreference='Stop'; $$simPath=(Get-Location).Path; $$buildPath=[IO.Path]::GetFullPath((Join-Path $$simPath 'build')); if ([IO.Path]::GetDirectoryName($$buildPath) -ne [IO.Path]::GetFullPath($$simPath)) { throw 'Unsafe build path' }; if (Test-Path -LiteralPath $$buildPath) { $$item=Get-Item -LiteralPath $$buildPath -Force; if ($$item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Refusing to clean a linked build directory' }; Remove-Item -LiteralPath $$buildPath -Recurse -Force }; Write-Output 'Removed sim/build'"
else
clean:
	@if [ -L "./build" ]; then echo "Refusing to clean a linked build directory"; exit 1; fi
	rm -rf -- "./build"
endif

help:
	@echo make sim                      - Compile, run all suites, exit Questa.
	@echo make sim SUITE=top            - Run one suite in console.
	@echo make gui                      - Open GUI for top; wait for Run commands.
	@echo make gui SUITE=acs RUN=1      - Open GUI, run selected suite, keep GUI.
	@echo make compile                  - Compile only.
	@echo make golden                   - Run golden file test on console.
	@echo make gui SUITE=golden RUN=1   - Run golden file test with GUI.
	@echo make clean                    - Remove sim/build; close Questa first.
	@echo make acsu SEED=24680          - Batch alias for ACS unit tests.
	@echo SUITE: all, bmu, acs, acsu, best, top, golden. GUI requires one suite.
	@echo all runs the five vplan suites; golden is selected separately.
	@echo GOLDEN_DIR defaults to project/tb/golden_inout, input.txt is 16 bits, output.txt is 8 bits.
	@echo Set VSIM to the executable path if needed. Logs and waves: sim/build.
