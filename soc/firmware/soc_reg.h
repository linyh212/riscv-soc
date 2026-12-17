#ifndef __SOC_REGS_H__
#define __SOC_REGS_H__

#include <stdint.h>

// === Console MMIO ===
#define CTRL_BASE        0x00200000
#define CTRL_OUT         0x4
#define CTRL_CTRL        0x8

// === Timer MMIO ===
#define TIMER_BASE       0x00300000
#define TIMER_CTRL       0x00
#define TIMER_PRESCALER  0x04
#define TIMER_VALUE      0x08
#define TIMER_COMPARE    0x0C

// === APB Peripherals Base Addresses (0x2000_0000 ~ 0x2000_FFFF) ===
#define APB_UART_BASE    0x20000000UL
#define APB_GPIO_BASE    0x20001000UL
#define APB_I2C_BASE     0x20002000UL
// --- 1. APB UART (16550 Compatible) ---
#define UART_RBR         (*(volatile uint32_t *)(APB_UART_BASE + 0x00)) // Read: Rx Buffer (DLAB=0)
#define UART_THR         (*(volatile uint32_t *)(APB_UART_BASE + 0x00)) // Write: Tx Holding (DLAB=0)
#define UART_DLL         (*(volatile uint32_t *)(APB_UART_BASE + 0x00)) // R/W: Divisor Latch Low (DLAB=1)
#define UART_IER         (*(volatile uint32_t *)(APB_UART_BASE + 0x04)) // R/W: Interrupt Enable (DLAB=0)
#define UART_DLM         (*(volatile uint32_t *)(APB_UART_BASE + 0x04)) // R/W: Divisor Latch High (DLAB=1)
#define UART_IIR         (*(volatile uint32_t *)(APB_UART_BASE + 0x08)) // Read: Interrupt ID
#define UART_FCR         (*(volatile uint32_t *)(APB_UART_BASE + 0x08)) // Write: FIFO Control
#define UART_LCR         (*(volatile uint32_t *)(APB_UART_BASE + 0x0C)) // R/W: Line Control
#define UART_MCR         (*(volatile uint32_t *)(APB_UART_BASE + 0x10)) // R/W: Modem Control
#define UART_LSR         (*(volatile uint32_t *)(APB_UART_BASE + 0x14)) // Read: Line Status
#define UART_MSR         (*(volatile uint32_t *)(APB_UART_BASE + 0x18)) // Read: Modem Status
#define UART_SCR         (*(volatile uint32_t *)(APB_UART_BASE + 0x1C)) // R/W: Scratch
#define UART_LSR_DR      (1U << 0) // Data Ready
#define UART_LSR_THRE    (1U << 5) // Transmitter Holding Register Empty
#define UART_LCR_DLAB    (1U << 7) // Divisor Latch Access Bit
/// --- 2. APB GPIO (PULP apb_gpio) ---
#define GPIO_PADDIR      (*(volatile uint32_t *)(APB_GPIO_BASE + 0x00)) // 0: Input, 1: Output
#define GPIO_GPIOEN      (*(volatile uint32_t *)(APB_GPIO_BASE + 0x04)) // 1: Enable Input Sampling
#define GPIO_PADIN       (*(volatile uint32_t *)(APB_GPIO_BASE + 0x08)) // Read Input Pins
#define GPIO_PADOUT      (*(volatile uint32_t *)(APB_GPIO_BASE + 0x0C)) // Write Output Pins
#define GPIO_PADOUTSET   (*(volatile uint32_t *)(APB_GPIO_BASE + 0x10)) // Set Output Bits
#define GPIO_PADOUTCLR   (*(volatile uint32_t *)(APB_GPIO_BASE + 0x14)) // Clear Output Bits
#define GPIO_INTEN       (*(volatile uint32_t *)(APB_GPIO_BASE + 0x18)) // Interrupt Enable
#define GPIO_INTTYPE0    (*(volatile uint32_t *)(APB_GPIO_BASE + 0x1C)) // Int Type [15:0]
#define GPIO_INTTYPE1    (*(volatile uint32_t *)(APB_GPIO_BASE + 0x20)) // Int Type [31:16]
#define GPIO_INTSTATUS   (*(volatile uint32_t *)(APB_GPIO_BASE + 0x24)) // Read-to-Clear Int Status
// --- 3. APB I2C (PULP apb_i2c) ---
#define I2C_PRE          (*(volatile uint32_t *)(APB_I2C_BASE + 0x00))  // Clock Prescaler (16-bit)
#define I2C_CTR          (*(volatile uint32_t *)(APB_I2C_BASE + 0x04))  // Control Reg ([7]: EN, [6]: IEN)
#define I2C_RXR          (*(volatile uint32_t *)(APB_I2C_BASE + 0x08))  // Receive Data Reg
#define I2C_SR           (*(volatile uint32_t *)(APB_I2C_BASE + 0x0C))  // Status Reg (Read)
#define I2C_TXR          (*(volatile uint32_t *)(APB_I2C_BASE + 0x10))  // Transmit Data Reg
#define I2C_CMD          (*(volatile uint32_t *)(APB_I2C_BASE + 0x14))  // Command Reg (Write)
#define I2C_CMD_STA      (1U << 7) // Generate START
#define I2C_CMD_STO      (1U << 6) // Generate STOP
#define I2C_CMD_RD       (1U << 5) // Read from slave
#define I2C_CMD_WR       (1U << 4) // Write to slave
#define I2C_CMD_NACK     (1U << 3) // Send NACK (when RD)
#define I2C_CMD_IACK     (1U << 0) // Interrupt Acknowledge
#define I2C_SR_RXACK     (1U << 7) // Received ACK from slave (0 = ACK, 1 = NACK)
#define I2C_SR_BUSY      (1U << 6) // I2C bus busy
#define I2C_SR_AL        (1U << 5) // Arbitration lost
#define I2C_SR_TIP       (1U << 1) // Transfer in progress
#define I2C_SR_IF        (1U << 0) // Interrupt Flag

// === PLIC MMIO (0x0C00_0000) ===
#define PLIC_BASE          0x0C000000UL
#define PLIC_PRIORITY(id)  (*(volatile uint32_t *)(PLIC_BASE + (id) * 4))
#define PLIC_PENDING       (*(volatile uint32_t *)(PLIC_BASE + 0x001000))
#define PLIC_ENABLE        (*(volatile uint32_t *)(PLIC_BASE + 0x002000))
#define PLIC_THRESHOLD     (*(volatile uint32_t *)(PLIC_BASE + 0x200000))
#define PLIC_CLAIM         (*(volatile uint32_t *)(PLIC_BASE + 0x200004))
#define PLIC_SW_TRIG       (*(volatile uint32_t *)(PLIC_BASE + 0x200008))

// PLIC Interrupt Source IDs (matches test_top.v)
#define IRQ_TIMER          1
#define IRQ_UART           2
#define IRQ_GPIO           3
#define IRQ_I2C            4

#endif  // __SOC_REGS_H__
