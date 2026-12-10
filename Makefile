# --------------------------------------------------
# Basic and Path Configuration
# --------------------------------------------------
TOP        = test_top
GTKWAVE    = gtkwave

BUILD_DIR  = build
TARGET_BIN = $(BUILD_DIR)/V$(TOP)

# --------------------------------------------------
# Firmware and Test Program Binary Paths
# --------------------------------------------------
ISA_TEST_BIN = soc/firmware/isa_tests/test.bin
C_FW_DIR     = soc/firmware
C_FW_BIN     = $(C_FW_DIR)/firmware.bin
COREMARK_DIR = soc/coremark
COREMARK_BIN = $(COREMARK_DIR)/core_main.bin
COREMARK_ITERATIONS ?= 120
PLIC_BIN     = $(C_FW_DIR)/plic_test.bin
PERIPH_BIN   = $(C_FW_DIR)/periph_test.bin
BOOTROM_DIR  = soc/bootrom
BOOTROM_BIN  = $(BOOTROM_DIR)/bootrom.bin

# --------------------------------------------------
# Verilog Hardware Source and Include Paths
# --------------------------------------------------
V_SRC    = soc/rtl/core/test_top.v
V_SRC   += $(wildcard soc/rtl/device/*.v)
V_SRC   += soc/rtl/device/ip/apb_gpio/rtl/apb_gpio.sv
V_SRC   += $(wildcard soc/rtl/device/ip/apb_i2c/*.sv)
V_SRC   += soc/rtl/device/ip/apb_uart/src/apb_uart.sv
V_SRC   += soc/rtl/core/pipe_crtl.v
V_SRC   += $(wildcard soc/rtl/core/interrupt_ctrl.v)
V_SRC   += $(wildcard soc/rtl/core/if/*.v)
V_SRC   += $(wildcard soc/rtl/core/id/*.v)
V_SRC   += $(wildcard soc/rtl/core/exe/*.v)
V_SRC   += $(wildcard soc/rtl/core/mem/*.v)
V_SRC   += $(wildcard soc/rtl/core/wb/*.v)
V_SRC   += $(wildcard soc/rtl/memory/*.v)

INC      = -Isoc/rtl/include -Isoc/rtl/device/ip/apb_i2c -Isoc/rtl/device/ip/apb_uart/src

# --------------------------------------------------
# C++ Testbench Source Files
# --------------------------------------------------
SIM_SRC  = $(wildcard soc/sim/*.cpp)

# --------------------------------------------------
# Phony Targets and Default Rules
# --------------------------------------------------
.PHONY: all run run_c coremark test wave clean build_c_fw build_cm build_plic build_periph build_bootrom plic periph

all: run

# --------------------------------------------------
# Firmware Compilation Rules
# --------------------------------------------------
$(ISA_TEST_BIN): soc/firmware/isa_tests/test.S
	$(MAKE) -C soc/firmware/isa_tests

build_c_fw:
	$(MAKE) -C $(C_FW_DIR)

build_cm:
	$(MAKE) -C $(COREMARK_DIR) clean
	$(MAKE) -C $(COREMARK_DIR) ITERATIONS=$(COREMARK_ITERATIONS)

build_plic:
	$(MAKE) -C $(C_FW_DIR) APP=plic_test

build_periph:
	$(MAKE) -C $(C_FW_DIR) APP=periph_test

build_bootrom: $(BOOTROM_BIN)

$(BOOTROM_BIN): $(BOOTROM_DIR)/boot.S $(BOOTROM_DIR)/boot.c $(BOOTROM_DIR)/bootrom.ld
	$(MAKE) -C $(BOOTROM_DIR)

# --------------------------------------------------
# Verilator Hardware Translation and Compilation
# --------------------------------------------------
$(TARGET_BIN): $(V_SRC) $(SIM_SRC)
	@mkdir -p $(BUILD_DIR)
	verilator -Wall -Wno-fatal --no-timing \
		-Wno-TIMESCALEMOD -Wno-VARHIDDEN -Wno-PINCONNECTEMPTY \
		-Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-CASEINCOMPLETE \
		-Wno-ASSIGNDLY -Wno-EOFNEWLINE \
		--cc --exe --build \
		$(INC) \
		--Mdir $(BUILD_DIR) \
		--trace \
		--top-module $(TOP) \
		$(V_SRC) $(SIM_SRC)

# --------------------------------------------------
# Simulation Execution and Test Commands
# --------------------------------------------------
run: $(ISA_TEST_BIN) $(TARGET_BIN) $(BOOTROM_BIN)
	./$(TARGET_BIN) $(ISA_TEST_BIN)

run_c: build_c_fw $(TARGET_BIN) $(BOOTROM_BIN)
	@mkdir -p log
	./$(TARGET_BIN) $(C_FW_BIN)

coremark: build_cm $(TARGET_BIN) $(BOOTROM_BIN)
	@mkdir -p log
	./$(TARGET_BIN) $(COREMARK_BIN)

test: $(TARGET_BIN) $(BOOTROM_BIN)
	$(MAKE) -C soc/firmware/isa_tests
	python3 soc/test_all_isa.py

plic: build_plic $(TARGET_BIN) $(BOOTROM_BIN)
	@mkdir -p log
	./$(TARGET_BIN) $(PLIC_BIN)

periph: build_periph $(TARGET_BIN) $(BOOTROM_BIN)
	@mkdir -p log
	./$(TARGET_BIN) $(PERIPH_BIN)

# --------------------------------------------------
# Waveform Viewing and Environment Cleanup
# --------------------------------------------------
wave: run
	$(GTKWAVE) wave.vcd &

clean:
	if [ -f soc/firmware/isa_tests/Makefile ]; then $(MAKE) -C soc/firmware/isa_tests clean; fi
	if [ -f $(C_FW_DIR)/Makefile ]; then $(MAKE) -C $(C_FW_DIR) clean; fi
	if [ -f $(COREMARK_DIR)/Makefile ]; then $(MAKE) -C $(COREMARK_DIR) clean; fi
	if [ -f $(BOOTROM_DIR)/Makefile ]; then $(MAKE) -C $(BOOTROM_DIR) clean; fi
	rm -rf $(BUILD_DIR) wave.vcd log/
