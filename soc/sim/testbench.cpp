#include <cstdint>
#include <iostream>
#include <memory>
#include <string>
#include <verilated.h>
#include <verilated_vcd_c.h>

#include "Vtest_top.h"
#include "Vtest_top_dpram__R100000_RB14.h"
#include "Vtest_top_regfile.h"
#include "Vtest_top_test_top.h"

void sim_mem_load_bin(Vtest_top_dpram__R100000_RB14 *rom, Vtest_top_dpram__R100000_RB14 *ram, std::string fn);
void sim_bootrom_load_bin(Vtest_top_boot_rom *bootrom, std::string fn);

namespace
{
    constexpr const char *kDefaultBinPath = "soc/firmware/isa_tests/test.bin";
    constexpr int kResetCycles = 5;
    constexpr uint64_t kIsaMaxCycles = 100'000ULL;
    constexpr uint64_t kCoremarkMaxCycles = 1'000'000'000ULL;
    vluint64_t main_time = 0;

    struct VirtualBoard
    {
        bool prev_scl = true;
        bool prev_sda = true;
        bool active = false;
        bool is_read = false;
        int bit_cnt = 0; // 0..7: 資料位元, 8: ACK 位元
        bool slave_drive_low = false;
        uint8_t shift_reg = 0;
        uint8_t sensor_val = 0x42;

        void update(Vtest_top *top)
        {
            top->uart_rx_i = top->uart_tx_o;
            top->gpio_in_i = (top->gpio_out_o & 0x0000FFFFU) << 16;

            if (top->rst_i)
            {
                prev_scl = true;
                prev_sda = true;
                active = false;
                is_read = false;
                bit_cnt = 0;
                slave_drive_low = false;
                shift_reg = 0;
                top->i2c_slave_sda_i = 1;
                return;
            }

            bool scl = (top->i2c_scl_bus_o != 0);
            bool sda = (top->i2c_sda_bus_o != 0);

            // 1. 偵測 START (SCL=1 時 SDA 下降) 與 STOP (SCL=1 時 SDA 上升)
            if (prev_scl && scl)
            {
                if (!active && prev_sda && !sda)
                {
                    // 僅在閒置狀態偵測 START
                    active = true;
                    is_read = false;
                    bit_cnt = 0;
                    shift_reg = 0;
                    slave_drive_low = false;
                }
                else if (active && !prev_sda && sda && !slave_drive_low)
                {
                    // STOP Condition
                    active = false;
                    is_read = false;
                    bit_cnt = 0;
                    slave_drive_low = false;
                }
            }

            if (active)
            {
                // 2. SCL 上升沿：採樣 Master 資料位元
                if (!prev_scl && scl)
                {
                    if (!is_read && bit_cnt < 8)
                    {
                        shift_reg = static_cast<uint8_t>((shift_reg << 1) | (sda ? 1 : 0));
                    }
                    bit_cnt++;
                }
                // 3. SCL 下降沿：排程 Slave SDA 輸出（延遲 4 拍等 Master 釋放 SDA 匯流排）
                else if (prev_scl && !scl)
                {
                    if (!is_read)
                    {
                        if (bit_cnt == 8)
                        {
                            // 第 9 拍 (ACK)：若位址為 0x50 則回傳 ACK (拉低 SDA)
                            slave_drive_low = ((shift_reg >> 1) == 0x50);
                        }
                        else if (bit_cnt == 9)
                        {
                            // 第 9 拍結束：若為讀取指令 (0x50 + R)，下一拍開始送出 sensor_val Bit 7
                            bit_cnt = 0;
                            if ((shift_reg >> 1) == 0x50 && (shift_reg & 0x01))
                            {
                                is_read = true;
                                slave_drive_low = (((sensor_val >> 7) & 0x01) == 0);
                            }
                            else
                            {
                                slave_drive_low = false;
                            }
                        }
                    }
                    else
                    {
                        // 讀取模式：依序送出 Bit 6 ~ Bit 0，第 8 拍後釋放 SDA 讓 Master 送 NACK
                        if (bit_cnt < 8)
                        {
                            slave_drive_low = (((sensor_val >> (7 - bit_cnt)) & 0x01) == 0);
                        }
                        else if (bit_cnt == 8)
                        {
                            slave_drive_low = false;
                        }
                        else if (bit_cnt == 9)
                        {
                            bit_cnt = 0;
                            is_read = false;
                            slave_drive_low = false;
                        }
                    }
                }
            }

            top->i2c_slave_sda_i = slave_drive_low ? 0 : 1;
            prev_scl = scl;
            prev_sda = sda;
        }
    };

    void step_clock(Vtest_top *top, VirtualBoard &board, VerilatedVcdC *tfp = nullptr)
    {
        top->clk_i = 1;
        top->eval();
        if (tfp)
            tfp->dump(main_time++);

        top->clk_i = 0;
        top->eval();
        board.update(top);
        top->eval();
        if (tfp)
            tfp->dump(main_time++);
    }

    int check_gp_result(uint32_t gp, bool allow_halt_pass = false,
                        bool riscv_suite = false, uint32_t previous_gp = 0)
    {
        if (gp == 1)
        {
            std::cout << "\n[RESULT] PASS" << std::endl;
            return 0;
        }
        const bool failed = riscv_suite
                                ? (gp > 1 && (gp & 1U) && gp == ((previous_gp << 1) | 1U))
                                : (gp > 1 && (gp & 1U));
        if (failed)
        {
            int failed_case = static_cast<int>(gp >> 1);
            std::cout << "\n[RESULT] FAIL (Test Case #" << failed_case << ")" << std::endl;
            return failed_case;
        }
        if (allow_halt_pass)
        {
            std::cout << "\n[RESULT] PASS (Halted by console software request)" << std::endl;
            return 0;
        }
        return -1;
    }
}

int main(int argc, char **argv)
{
    Verilated::commandArgs(argc, argv);
    auto top = std::make_unique<Vtest_top>();
    VirtualBoard board;

    std::string bin_file = (argc > 1) ? argv[1] : kDefaultBinPath;
    bool is_periph_test = (bin_file.find("periph_test") != std::string::npos);
    bool is_isa_test = (bin_file.find("/isa/generated/") != std::string::npos) ||
                       (bin_file.find("/isa_tests/") != std::string::npos) ||
                       (bin_file == kDefaultBinPath);
    bool is_riscv_isa_suite = (bin_file.find("/isa/generated/") != std::string::npos);

    std::unique_ptr<VerilatedVcdC> tfp = nullptr;
    if (is_isa_test || is_periph_test)
    {
        Verilated::traceEverOn(true);
        tfp = std::make_unique<VerilatedVcdC>();
        top->trace(tfp.get(), 99);
        tfp->open("wave.vcd");
    }

    sim_bootrom_load_bin(top->test_top->boot_rom0, "./soc/bootrom/bootrom.bin");
    sim_mem_load_bin(top->test_top->dpram0, top->test_top->dpram0, bin_file);

    top->rst_i = 1;
    for (int i = 0; i < kResetCycles; ++i)
    {
        step_clock(top.get(), board, tfp.get());
    }
    top->rst_i = 0;

    const uint64_t max_cycles = is_isa_test ? kIsaMaxCycles : kCoremarkMaxCycles;
    uint64_t current_cycle = 0;
    int exit_code = -1;
    uint32_t previous_gp = 0;

    while (!Verilated::gotFinish() && current_cycle < max_cycles)
    {
        step_clock(top.get(), board, tfp.get());
        current_cycle++;

        uint32_t gp = top->test_top->regfile0->regs[3];
        if (is_isa_test)
        {
            exit_code = check_gp_result(gp, false, is_riscv_isa_suite, previous_gp);
            if (exit_code != -1)
                break;
            previous_gp = gp;
        }
        if (top->test_top->__PVT__console_halt_o)
        {
            if (is_periph_test)
            {
                exit_code = check_gp_result(gp);
                if (exit_code == -1)
                {
                    std::cout << "\n[RESULT] FAIL (Peripheral test halted without a result marker)" << std::endl;
                    exit_code = 1;
                }
            }
            else
            {
                exit_code = check_gp_result(gp, true);
            }
            break;
        }
    }

    if (exit_code == -1)
    {
        std::cout << "\n[RESULT] TIMEOUT after " << current_cycle
                  << " cycles at PC=0x" << std::hex << top->pc_o << std::dec
                  << std::endl;
    }
    top->final();
    if (tfp)
        tfp->close();
    return exit_code;
}
