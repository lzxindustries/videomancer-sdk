# Videomancer SDK - FPGA Build Makefile
# Copyright (C) 2025 LZX Industries LLC
# SPDX-License-Identifier: GPL-3.0-only

# Root paths (must be provided by caller)
VIDEOMANCER_SDK_ROOT ?= ..
PROJECT_ROOT ?= $(VIDEOMANCER_SDK_ROOT)/programs/$(PROGRAM)
BUILD_ROOT ?= $(VIDEOMANCER_SDK_ROOT)/build/programs/$(PROGRAM)

PROGRAM = passthru
CONFIG = hd_analog
DEVICE = hx4k
PACKAGE = tq144
FREQUENCY = 74.25
HARDWARE = rev_b
CORE = yuv444_30b
PLATFORM = ice40
SEED ?= 1
# Seconds each nextpnr attempt may take before the next seed is tried
# (2026-09-27: seed 1 spun for ten minutes on two SD Standalone designs and
# died in router1; the next seed routed them in seconds). Retries SEED,
# SEED+1 and SEED+2; the seed that closed is reported on stdout. SIGKILL: on
# 2026-09-27 a TERM-limited attempt ran 48 minutes, so the router does not
# stop on SIGTERM.
NEXTPNR_TIMEOUT ?= 300
# Optional synth_ice40 flags from program TOML firmware.synth_opts (e.g. -abc2).
SYNTH_OPTS ?=

VHD_FILES = $(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/core/rtl/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/core/${CORE}/rtl/*.vhd) \
	$(VIDEOMANCER_SDK_ROOT)/fpga/common/rtl/core_config/$(CONFIG)_pkg.vhd \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/common/rtl/serial/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/common/rtl/dsp/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/common/rtl/utils/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/common/rtl/video_stream/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/common/rtl/video_timing/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/common/rtl/video_sync/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/platform/$(PLATFORM)/rtl/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/fpga/hardware/$(HARDWARE)/rtl/*.vhd) \
	$(wildcard $(VIDEOMANCER_SDK_ROOT)/third_party/SiliconBlue/rtl/sb_*.vhd) \
	$(wildcard $(PROJECT_ROOT)/*.vhd)

PCF_FILE = \
	$(VIDEOMANCER_SDK_ROOT)/fpga/hardware/$(HARDWARE)/constraints/pin_map.pcf

BUILD_PREFIX = $(BUILD_ROOT)/bitstreams/
BIN_FILE = $(BUILD_PREFIX)$(CONFIG).bin
JSON_FILE = $(BUILD_PREFIX)$(CONFIG).json
ASC_FILE = $(BUILD_PREFIX)$(CONFIG).asc

all: $(BIN_FILE)

$(JSON_FILE): $(VHD_FILES)
	@mkdir -p $(dir $@)
	yosys -m ghdl -p 'ghdl --std=08 $^ -e hardware_top; synth_ice40 $(SYNTH_OPTS) -json $@'

$(ASC_FILE): $(JSON_FILE)
	@mkdir -p $(dir $@)
	@rm -f $(BIN_FILE)
	@rm -f $@
	@for s in $(SEED) $$(( $(SEED) + 1 )) $$(( $(SEED) + 2 )); do \
	  echo "nextpnr-ice40 --$(DEVICE) --package $(PACKAGE) --pcf $(PCF_FILE) --freq $(FREQUENCY) --json $< --asc $@ --seed $$s --timing-allow-fail"; \
	  if timeout -s KILL $(NEXTPNR_TIMEOUT) nextpnr-ice40 --$(DEVICE) --package $(PACKAGE) --pcf $(PCF_FILE) --freq $(FREQUENCY) --json $< --asc $@ --seed $$s --timing-allow-fail; then \
	    echo "nextpnr: placed and routed with seed $$s"; break; \
	  else \
	    echo "nextpnr: seed $$s failed or exceeded $(NEXTPNR_TIMEOUT) s, trying the next seed"; rm -f $@; \
	  fi; \
	done; test -f $@

$(BIN_FILE): $(ASC_FILE)
	icepack $< $@

prog: $(BIN_FILE)
	iceprog $<

clean:
	rm -f $(JSON_FILE) $(ASC_FILE) $(BIN_FILE)

.SECONDARY:

.PHONY: all prog clean