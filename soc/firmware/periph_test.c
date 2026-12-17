#include "soc_reg.h"
#include "kprintf.h"
#include "util.h"

static void uart_init(void)
{
    UART_LCR = UART_LCR_DLAB;
    UART_DLL = 16;
    UART_DLM = 0;
    UART_LCR = 0x03;
    UART_FCR = 0x07;
    UART_MCR = 0x00;
    for (volatile int d = 0; d < 100; d++)
        ;
}

static void uart_putc(char c)
{
    while ((UART_LSR & UART_LSR_THRE) == 0)
        ;
    UART_THR = (uint32_t)c;
}

static int uart_getc_timeout(char *out)
{
    for (int t = 0; t < 50000; t++)
    {
        if (UART_LSR & UART_LSR_DR)
        {
            *out = (char)(UART_RBR & 0xFF);
            return 0;
        }
    }
    return -1;
}

static volatile uint32_t i2c_last_status;

static void periph_test_exit(uint32_t result)
{
    // The simulator uses x3 (gp) to distinguish a successful halt from a
    // firmware-reported failure. Odd values greater than one encode failures.
    asm volatile("mv gp, %0" ::"r"(result) : "gp");
    sim_halt();
    for (;;)
    {
        asm volatile("nop");
    }
}

static inline __attribute__((always_inline)) int i2c_wait_done_timeout(void)
{
    for (int t = 0; t < 100000; t++)
    {
        if (I2C_SR & I2C_SR_IF)
        {
            i2c_last_status = I2C_SR;
            I2C_CMD = I2C_CMD_IACK;
            return 0;
        }
    }
    return -1;
}

int main(void)
{
    kprintf("=== APB Peripherals Integration Test ===\n");
    // 1. GPIO 測試
    GPIO_PADDIR = 0x0000FFFF;
    GPIO_GPIOEN = 0xFFFFFFFF;
    GPIO_PADOUT = 0x0000A5A5;
    for (volatile int d = 0; d < 5; d++)
        ;
    uint32_t gpio_val = (GPIO_PADIN >> 16) & 0xFFFF;
    if (gpio_val == 0xA5A5)
    {
        kprintf("[PASS] GPIO Loopback: wrote 0xA5A5, read 0x%x\n", gpio_val);
    }
    else
    {
        kprintf("[FAIL] GPIO Loopback: expected 0xA5A5, got 0x%x\n", gpio_val);
        periph_test_exit(3);
    }
    // 2. UART Loopback 測試
    uart_init();
    const char *msg = "Hello APB UART!";
    static char rx_buf[32] __attribute__((aligned(4)));
    int idx = 0;
    for (int i = 0; msg[i] != '\0'; i++)
    {
        uart_putc(msg[i]);
        char ch;
        if (uart_getc_timeout(&ch) != 0)
        {
            kprintf("[FAIL] UART timeout at char %d, LSR=0x%x\n", i, UART_LSR);
            periph_test_exit(5);
        }
        rx_buf[idx++] = ch;
    }
    rx_buf[idx] = '\0';
    kprintf("[PASS] UART Loopback received: \"");
    for (int i = 0; i < idx; i++)
    {
        kprintf("%c", rx_buf[i]);
    }
    kprintf("\"\n");
    // 3. I2C 虛擬感測器讀取測試
    I2C_PRE = 16;
    I2C_CTR = 0x80;
    for (volatile int d = 0; d < 200; d++)
        ;
    I2C_TXR = (0x50 << 1) | 1;
    I2C_CMD = I2C_CMD_STA | I2C_CMD_WR;
    if (i2c_wait_done_timeout() != 0)
    {
        kprintf("[FAIL] I2C address phase timeout, SR=0x%x\n", I2C_SR);
        periph_test_exit(7);
    }
    if (i2c_last_status & I2C_SR_AL)
    {
        kprintf("[FAIL] I2C arbitration lost during address phase! SR=0x%x\n", i2c_last_status);
        periph_test_exit(9);
    }
    if (i2c_last_status & I2C_SR_RXACK)
    {
        kprintf("[FAIL] I2C Slave NACK on address phase! SR=0x%x\n", i2c_last_status);
        periph_test_exit(11);
    }
    I2C_CMD = I2C_CMD_RD | I2C_CMD_NACK;
    if (i2c_wait_done_timeout() != 0)
    {
        kprintf("[FAIL] I2C data phase timeout, SR=0x%x\n", I2C_SR);
        periph_test_exit(13);
    }
    uint32_t sensor_data = I2C_RXR & 0xFF;
    I2C_CMD = I2C_CMD_STO;
    if (i2c_wait_done_timeout() != 0)
    {
        kprintf("[FAIL] I2C stop phase timeout, SR=0x%x\n", I2C_SR);
        periph_test_exit(15);
    }
    if (sensor_data == 0x42)
    {
        kprintf("[PASS] I2C Read Sensor Data: 0x%x\n", sensor_data);
    }
    else
    {
        kprintf("[FAIL] I2C Read Sensor Data: expected 0x42, got 0x%x\n", sensor_data);
        periph_test_exit(17);
    }
    kprintf("=== All APB Peripheral Tests Completed ===\n");
    periph_test_exit(1);
    return 0;
}