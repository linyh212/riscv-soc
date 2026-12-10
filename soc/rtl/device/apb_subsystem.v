`include "defines.v"

module apb_subsystem (
    input wire                  clk_i,
    input wire                  rst_i,
    input wire                  req_i,
    input wire                  we_i,
    input wire[`ADDR_WIDTH-1:0] addr_i,
    input wire[`DATA_WIDTH-1:0] wdata_i,
    output reg[`DATA_WIDTH-1:0] rdata_o,
    output wire                 ready_o,
    
    output wire                 uart_irq_o,
    output wire                 gpio_irq_o,
    output wire                 i2c_irq_o,

    output wire                 uart_tx_o,
    input wire                  uart_rx_i,
    input wire[31:0]            gpio_in_i,
    output wire[31:0]           gpio_out_o,
    output wire[31:0]           gpio_dir_o,
    input wire                  i2c_scl_i,
    output wire                 i2c_scl_o,
    output wire                 i2c_scl_oen_o,
    input wire                  i2c_sda_i,
    output wire                 i2c_sda_o,
    output wire                 i2c_sda_oen_o
);
    wire rst_ni = ~rst_i;
    // --- 1. APB Master Bridge FSM ---
    localparam ST_IDLE = 2'b00;
    localparam ST_SETUP = 2'b01;
    localparam ST_ACCESS = 2'b10;
    reg[1:0]    state, next_state;
    reg[31:0]   paddr_q;
    reg[31:0]   pwdata_q;
    reg         pwrite_q;
    reg[2:0]    psel_q;
    // Address Decode:
    // 0x2000_0xxx -> UART (psel[0])
    // 0x2000_1xxx -> GPIO (psel[1])
    // 0x2000_2xxx -> I2C  (psel[2])
    wire[2:0] psel_decode = (addr_i[15:12] == 4'h0) ? 3'b001 :
                            (addr_i[15:12] == 4'h1) ? 3'b010 :
                            (addr_i[15:12] == 4'h2) ? 3'b100 : 3'b000;
    wire[2:0]   psel;
    wire        penable;
    wire[31:0]  paddr;
    wire[31:0]  pwdata;
    wire        pwrite;
    assign psel = (state == ST_SETUP || state == ST_ACCESS) ? psel_q : 3'b000;
    assign penable = (state == ST_ACCESS);
    assign paddr = paddr_q;
    assign pwdata = pwdata_q;
    assign pwrite = pwrite_q;
    wire[31:0]  prdata_uart, prdata_gpio, prdata_i2c;
    wire        pready_uart, pready_gpio, pready_i2c;
    /* verilator lint_off UNUSEDSIGNAL */
    wire        pslverr_uart, pslverr_gpio, pslverr_i2c;
    /* verilator lint_on UNUSEDSIGNAL */
    wire pready_mux = (psel[0] & pready_uart) | (psel[1] & pready_gpio) | (psel[2] & pready_i2c) | (psel == 3'b000);
    always @(posedge clk_i) begin
        if(rst_i) begin
            state <= ST_IDLE;
            paddr_q <= 32'b0;
            pwdata_q <= 32'b0;
            pwrite_q <= 1'b0;
            psel_q <= 3'b000;
        end else begin
            state <= next_state;
            if(state == ST_IDLE && req_i) begin
                paddr_q <= addr_i;
                pwdata_q <= wdata_i;
                pwrite_q <= we_i;
                psel_q <= psel_decode;
            end else if (state == ST_ACCESS && pready_mux) begin
                psel_q <= 3'b000;
            end
        end
    end
    always @(*) begin
        next_state = state;
        case (state)
            ST_IDLE: if(req_i) next_state = ST_SETUP;
            ST_SETUP: next_state = ST_ACCESS;
            ST_ACCESS: if(pready_mux) next_state = ST_IDLE;
            default: next_state = ST_IDLE;
        endcase
    end
    assign ready_o = (state == ST_ACCESS) && pready_mux;
    always @(*) begin
        case (psel_q)
            3'b001: rdata_o = prdata_uart;
            3'b010: rdata_o = prdata_gpio;
            3'b100: rdata_o = prdata_i2c;
            default: rdata_o = 32'h0;
        endcase
    end
    // --- 2. PULP APB Peripherals Instantiation ---
    apb_uart u_apb_uart (
        .CLK(clk_i),
        .RSTN(rst_ni),
        .PSEL(psel[0]),
        .PENABLE(penable),
        .PWRITE(pwrite),
        .PADDR(paddr[4:2]),
        .PWDATA(pwdata),
        .PRDATA(prdata_uart),
        .PREADY(pready_uart),
        .PSLVERR(pslverr_uart),
        .INT(uart_irq_o),
        /* verilator lint_off PINCONNECTEMPTY */
        .OUT1N(),
        .OUT2N(),
        .RTSN(),
        .DTRN(),
        /* verilator lint_on PINCONNECTEMPTY */
        .CTSN(1'b0),
        .DSRN(1'b0),
        .DCDN(1'b0),
        .RIN(1'b0),
        .SIN(uart_rx_i),
        .SOUT(uart_tx_o)
    );
    apb_gpio u_apb_gpio (
        .HCLK(clk_i),
        .HRESETn(rst_ni),
        .dft_cg_enable_i(1'b0),
        .PADDR(paddr[11:0]),
        .PWDATA(pwdata),
        .PWRITE(pwrite),
        .PSEL(psel[1]),
        .PENABLE(penable),
        .PRDATA(prdata_gpio),
        .PREADY(pready_gpio),
        .PSLVERR(pslverr_gpio),
        .gpio_in(gpio_in_i),
        .gpio_in_sync(),
        .gpio_out(gpio_out_o),
        .gpio_dir(gpio_dir_o),
        .gpio_padcfg(),
        .interrupt(gpio_irq_o)
    );
    apb_i2c u_apb_i2c (
        .HCLK(clk_i),
        .HRESETn(rst_ni),
        .PADDR(paddr[11:0]),
        .PWDATA(pwdata),
        .PWRITE(pwrite),
        .PSEL(psel[2]),
        .PENABLE(penable),
        .PRDATA(prdata_i2c),
        .PREADY(pready_i2c),
        .PSLVERR(pslverr_i2c),
        .interrupt_o(i2c_irq_o),
        .scl_pad_i(i2c_scl_i),
        .scl_pad_o(i2c_scl_o),
        .scl_padoen_o(i2c_scl_oen_o),
        .sda_pad_i(i2c_sda_i),
        .sda_pad_o(i2c_sda_o),
        .sda_padoen_o(i2c_sda_oen_o)
    );
endmodule
