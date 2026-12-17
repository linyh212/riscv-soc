# RISC-V SoC Design

A Verilog RV32 (`rv32imazicsr`) System-on-Chip (SoC) simulated with Verilator and verified using bare-metal firmware via a C++ testbench.

- **Technical Documentation & Logs**: [HackMD note](https://hackmd.io/@linyh212/rJZLTEnpfl)

## Features

- **5-Stage Pipelined Core**: IF (with branch predictor), ID, EX, MEM, WB, plus Machine-mode CSRs and interrupt handling
- **Memory Hierarchy**: BootROM, I-Cache, D-Cache, and 1 MiB Dual-Port RAM
- **Interrupt Controllers**: CLINT and PLIC (priority arbitration & level-triggered Claim/Complete)
- **APB Subsystem**: UART (16550), GPIO, and I2C Master with software loopback verification

## Requirements

- Verilator
- RISC-V GNU Toolchain (`gcc`, `objcopy`, `objdump`)
- GNU Make, C++ compiler, Python 3, GTKWave (optional)

## Quick Start

```sh
make clean && make                              # Build ISA tests, Verilator simulator, and run default test
make test                                       # Run full ISA test suite (soc/test_all_isa.py)
make periph                                     # Run APB (GPIO + UART + I2C) peripheral polling test (periph_test.bin)
./build/Vtest_top soc/firmware/plic_test.bin    # Run PLIC & peripheral IRQ test
make build_c_fw && make run_c
make build_cm && make coremark
make wave                                       # Run default test and open wave.vcd in GTKWave
```

You can also load any custom firmware binary:

```sh
./build/Vtest_top path/to/firmware.bin
```

Normal completion prints `[RESULT] PASS`. For CoreMark, the default iteration count is `120` (override via `COREMARK_ITERATIONS`).

## Memory Map

| Device | Base Address | Description |
| --- | --- | --- |
| RAM | `0x00000000` | 1 MiB Main RAM |
| Console | `0x00200000` | Simulation output & halt control |
| Timer | `0x00300000` | Control, prescaler, counter, compare |
| CLINT | `0x02000000` | Software interrupt, `mtimecmp`, `mtime` |
| PLIC | `0x0C000000` | External interrupt controller |
| BootROM | `0x10000000` | 4 KiB initial boot ROM |
| APB Peripherals | `0x20000000` | UART (`+0x0000`), GPIO (`+0x1000`), I2C (`+0x2000`) |

## Project Structure

```text
soc/
├── bootrom/        # BootROM firmware (jumps to Main RAM)
├── coremark/       # CoreMark benchmark
├── firmware/       # Bare-metal tests (ISA, C, periph_test, plic_test)
├── rtl/
│   ├── core/       # 5-stage pipeline, branch predictor, CSR, interrupt ctrl
│   ├── memory/     # BootROM, I-Cache, D-Cache, DPRAM, RAM/ROM
│   ├── device/     # Bus, Console, Timer, CLINT, PLIC, APB subsystem (GPIO + UART + I2C) & IPs
│   └── include/    # Shared Verilog defines
├── sim/            # Verilator C++ testbench & memory loader
└── test_all_isa.py # Batch ISA test runner
```