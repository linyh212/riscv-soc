#include <stdint.h>
#include "kprintf.h"
#include "util.h"
#include "soc_reg.h"

#define MAX_CLAIMS 8

static volatile uint32_t claim_order[MAX_CLAIMS];
static volatile uint32_t irq_count = 0;

static volatile uint8_t uart_rx_data = 0;
static volatile uint32_t gpio_irq_status = 0;
static volatile uint32_t i2c_irq_fired = 0;

void __attribute__((interrupt, aligned(4))) trap_handler(void)
{
    uint32_t mcause;
    asm volatile("csrr %0, mcause" : "=r"(mcause));
    if (mcause == 0x8000000BU)
    {
        uint32_t id = PLIC_CLAIM;
        if (id != 0)
        {
            if (irq_count < MAX_CLAIMS)
            {
                claim_order[irq_count++] = id;
            }
            if (id == IRQ_TIMER)
            {
                *(volatile uint32_t *)(TIMER_BASE + TIMER_CTRL) = 0;
                *(volatile uint32_t *)(TIMER_BASE + TIMER_VALUE) = 0;
            }
            else if (id == IRQ_UART)
            {
                uart_rx_data = (uint8_t)(UART_RBR & 0xFF);
            }
            else if (id == IRQ_GPIO)
            {
                gpio_irq_status = GPIO_INTSTATUS;
                GPIO_INTEN = 0;
            }
            else if (id == IRQ_I2C)
            {
                i2c_irq_fired = 1;
                I2C_CMD = I2C_CMD_IACK;
            }
            PLIC_SW_TRIG &= ~(1U << id);
            PLIC_CLAIM = id;
        }
    }
}

static void uart_init_irq(void)
{
    UART_LCR = UART_LCR_DLAB;
    UART_DLL = 16;
    UART_DLM = 0;
    UART_LCR = 0x03;
    UART_FCR = 0x01;
    UART_IER = 0x01;
}

int main(void)
{
    kprintf("=== Starting PLIC & APB Peripheral IRQ Verification ===\n");
    asm volatile("csrw mtvec, %0" ::"r"((uint32_t)trap_handler));
    PLIC_PRIORITY(2) = 2;
    PLIC_PRIORITY(3) = 5;
    PLIC_THRESHOLD = 1;
    PLIC_ENABLE = (1U << 2) | (1U << 3);
    PLIC_SW_TRIG = (1U << 2) | (1U << 3);
    asm volatile("csrs mie, %0" ::"r"(1U << 11));
    asm volatile("csrs mstatus, %0" ::"r"(1U << 3));
    while (irq_count < 2)
        asm volatile("nop");
    kprintf("Arbitration order: first=%d, second=%d\n", claim_order[0], claim_order[1]);
    if (claim_order[0] != 3 || claim_order[1] != 2)
    {
        kprintf("[RESULT] FAIL (Priority arbitration mismatch)\n");
        sim_halt();
        return 1;
    }
    PLIC_PRIORITY(IRQ_TIMER) = 4;
    PLIC_ENABLE |= (1U << IRQ_TIMER);
    *(volatile uint32_t *)(TIMER_BASE + TIMER_PRESCALER) = 0;
    *(volatile uint32_t *)(TIMER_BASE + TIMER_VALUE) = 0;
    *(volatile uint32_t *)(TIMER_BASE + TIMER_COMPARE) = 50;
    *(volatile uint32_t *)(TIMER_BASE + TIMER_CTRL) = 1;
    while (irq_count < 3)
        asm volatile("nop");
    kprintf("[PASS] Timer0 PLIC IRQ claimed ID: %d\n", claim_order[2]);
    if (claim_order[2] != IRQ_TIMER)
    {
        kprintf("[RESULT] FAIL (Timer0 IRQ mismatch)\n");
        sim_halt();
        return 1;
    }
    PLIC_PRIORITY(IRQ_GPIO) = 3;
    PLIC_ENABLE |= (1U << IRQ_GPIO);
    GPIO_PADDIR = 0x1;
    GPIO_GPIOEN = (1U << 0) | (1U << 16);
    GPIO_PADOUT = 0x0;
    for (volatile int i = 0; i < 16; i++);
    GPIO_INTTYPE1 = 0x1;
    GPIO_INTEN = 1U << 16;
    GPIO_PADOUT = 0x1;
    while (irq_count < 4)
        asm volatile("nop");
    kprintf("[PASS] GPIO PLIC IRQ claimed ID: %d, status=0x%x\n", claim_order[3], gpio_irq_status);
    if (claim_order[3] != IRQ_GPIO)
    {
        kprintf("[RESULT] FAIL (GPIO IRQ mismatch)\n");
        sim_halt();
        return 1;
    }
    PLIC_PRIORITY(IRQ_UART) = 6;
    PLIC_ENABLE |= (1U << IRQ_UART);
    uart_init_irq();
    while (!(UART_LSR & UART_LSR_THRE))
        ;
    UART_THR = '!';
    while (irq_count < 5)
        asm volatile("nop");
    kprintf("[PASS] UART PLIC IRQ claimed ID: %d, rx='%c'\n", claim_order[4], uart_rx_data);
    if (claim_order[4] != IRQ_UART || uart_rx_data != '!')
    {
        kprintf("[RESULT] FAIL (UART IRQ mismatch)\n");
        sim_halt();
        return 1;
    }
    PLIC_PRIORITY(IRQ_I2C) = 4;
    PLIC_ENABLE |= (1U << IRQ_I2C);
    I2C_PRE = 1;
    I2C_CTR = (1U << 7) | (1U << 6);
    I2C_TXR = 0xA0;
    I2C_CMD = I2C_CMD_STA | I2C_CMD_WR;
    while (irq_count < 6)
        asm volatile("nop");
    kprintf("[PASS] I2C PLIC IRQ claimed ID: %d, fired=%d\n", claim_order[5], i2c_irq_fired);
    if (claim_order[5] != IRQ_I2C || !i2c_irq_fired)
    {
        kprintf("[RESULT] FAIL (I2C IRQ mismatch)\n");
        sim_halt();
        return 1;
    }
    kprintf("=== All PLIC & Peripheral IRQ Tests Completed ===\n");
    kprintf("[RESULT] PASS\n");
    sim_halt();
    return 0;
}
