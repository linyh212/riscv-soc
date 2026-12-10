`include "defines.v"

module test_top (
    input  wire                     clk_i,
    input  wire                     rst_i,
    output wire [`ADDR_WIDTH-1:0]   pc_o,
    output wire [`DATA_WIDTH-1:0]   if_inst_o,
    output wire [`DATA_WIDTH-1:0]   if_id_inst_o,
    output wire [`RDATA_WIDTH-1:0]  id_op1_o,
    output wire [`RDATA_WIDTH-1:0]  id_op2_o,
    output wire                     halt_o,
    // External Peripheral Pins (Chip Boundary)
    output wire                     uart_tx_o,
    input  wire                     uart_rx_i,
    input  wire [31:0]              gpio_in_i,
    output wire [31:0]              gpio_out_o,
    output wire [31:0]              gpio_dir_o,
    input  wire                     i2c_slave_sda_i,
    output wire                     i2c_scl_bus_o,
    output wire                     i2c_sda_bus_o
);
    localparam int NrDevices = 7;
    localparam int NrHosts = 1;
    localparam int MemSize = 32'h100000;
    localparam int MemAddrWidth = 20;

    `define HOST_CORE_PORT  0
    `define DEV_RAM         0
    `define DEV_CONSOLE     1
    `define DEV_TIMER       2
    `define DEV_CLINT       3
    `define DEV_BOOTROM     4
    `define DEV_PLIC        5
    `define DEV_APB         6

    // --- System Bus & Memory Map ---
    wire                        host_req[NrHosts];
    /* verilator lint_off UNUSEDSIGNAL */
    wire                        host_gnt[NrHosts];
    /* verilator lint_on UNUSEDSIGNAL */
    wire[`ADDR_WIDTH-1:0]       host_addr[NrHosts];
    wire                        host_we[NrHosts];
    wire[`DATA_WIDTH-1:0]       host_wdata[NrHosts];
    wire[`DATA_WIDTH-1:0]       host_rdata[NrHosts];
    wire                        device_req[NrDevices];
    wire[`ADDR_WIDTH-1:0]       device_addr[NrDevices];
    wire                        device_we[NrDevices];
    wire[`DATA_WIDTH-1:0]       device_wdata[NrDevices];
    wire[`DATA_WIDTH-1:0]       device_rdata[NrDevices];
    wire[`ADDR_WIDTH-1:0]       cfg_device_addr_base[NrDevices];
    wire[`ADDR_WIDTH-1:0]       cfg_device_addr_mask[NrDevices];

    // --- Core RAM & Boot ROM Interface ---
    wire[`ADDR_WIDTH-1:0]       core_ram_addr_o;
    wire[`DATA_WIDTH-1:0]       core_ram_data_o;
    wire[`DATA_WIDTH-1:0]       core_ram_data_i;
    wire                        core_ram_w_request_o;
    wire                        core_ram_ce_o;
    wire                        is_bootrom_if;
    reg                         is_bootrom_if_q;
    wire[`DATA_WIDTH-1:0]       ram_inst_o;
    wire[`ADDR_WIDTH-1:0]       ram_inst_addr_o;
    wire                        ram_inst_valid_o;
    wire[`ADDR_WIDTH-1:0]       if_inst_addr;
    wire[`DATA_WIDTH-1:0]       bootrom_inst_o;
    wire                        if_inst_valid;
    reg                         bootrom_inst_valid_q;

    // --- I-Cache & D-Cache ---
    wire                        icache_stallreq;
    wire                        icache_mem_ce;
    wire[`ADDR_WIDTH-1:0]       icache_mem_addr;
    wire[`DATA_WIDTH-1:0]       dpram_inst_data;
    wire                        dpram_inst_ready;
    wire                        is_fence_i;
    wire                        dcache_stallreq;
    wire                        dcache_bus_req;
    wire                        dcache_bus_we;
    wire[3:0]                   dcache_bus_mem_op;
    wire[`ADDR_WIDTH-1:0]       dcache_bus_addr;
    wire[`DATA_WIDTH-1:0]       dcache_bus_wdata;
    wire                        dpram_data_ready;
    wire                        mem_stallreq;

    // --- ISA Test & Halt ---
    wire                        mem_halt_o;
    wire                        console_halt_o;

    // --- IF Stage & IF/ID Pipeline ---
    wire[`ADDR_WIDTH-1:0]       pc_wire;
    wire                        ce_wire;
    wire[`ADDR_WIDTH-1:0]       rom_addr_i;
    reg[`ADDR_WIDTH-1:0]        if_inst_addr_o;
    wire[`ADDR_WIDTH-1:0]       if_id_inst_addr_o;

    // --- Branch Predictor ---
    wire                        bp_pred_taken;
    wire[`ADDR_WIDTH-1:0]       bp_pred_target;
    wire                        inst_pred_taken;
    wire[`ADDR_WIDTH-1:0]       inst_pred_target;
    wire                        if_id_pred_taken_o;
    wire[`ADDR_WIDTH-1:0]       if_id_pred_target_o;
    wire                        id_exe_pred_taken_o;
    wire[`ADDR_WIDTH-1:0]       id_exe_pred_target_o;
    wire                        exe_bp_update_en;
    wire                        exe_bp_actual_taken;
    wire[`ADDR_WIDTH-1:0]       exe_bp_actual_target;

    // --- ID Stage, Regfile & ID/EXE Pipeline ---
    wire[`RADDR_WIDTH-1:0]      id_reg1_addr_o;
    wire                        id_reg1_re_o;
    wire[`RDATA_WIDTH-1:0]      reg1_data_o;
    wire[`RADDR_WIDTH-1:0]      id_reg2_addr_o;
    wire                        id_reg2_re_o;
    wire[`RDATA_WIDTH-1:0]      reg2_data_o;
    wire[`DATA_WIDTH-1:0]       id_inst_o;
    wire                        id_reg_we_o;
    wire[`RADDR_WIDTH-1:0]      id_reg_waddr_o;
    wire                        id_csr_we_o;
    wire[`CSR_ADDR_WIDTH-1:0]   id_csr_addr_o;
    wire[`DATA_WIDTH-1:0]       id_exception_o;
    wire[`ADDR_WIDTH-1:0]       id_exception_pc_o;

    // --- ID/EXE -> EXE Stage ---
    wire[`DATA_WIDTH-1:0]       id_exe_inst_o;
    wire[`ADDR_WIDTH-1:0]       id_exe_inst_addr_o;
    wire[`RDATA_WIDTH-1:0]      id_exe_op1_o;
    wire[`RDATA_WIDTH-1:0]      id_exe_op2_o;
    wire                        id_exe_reg_we_o;
    wire[`RADDR_WIDTH-1:0]      id_exe_reg_waddr_o;
    wire                        id_exe_csr_we_o;
    wire[`CSR_ADDR_WIDTH-1:0]   id_exe_csr_addr_o;
    wire[`DATA_WIDTH-1:0]       id_exe_exception_o;
    wire[`ADDR_WIDTH-1:0]       id_exe_exception_pc_o;

    // --- EXE Stage & EXE/MEM Pipeline ---
    wire[`CSR_ADDR_WIDTH-1:0]   exe_csr_raddr_o;
    wire[`DATA_WIDTH-1:0]       csr_rdata_o;
    wire[`RADDR_WIDTH-1:0]      exe_reg_waddr_o;
    wire                        exe_reg_we_o;
    wire[`RDATA_WIDTH-1:0]      exe_reg_wdata_o;
    wire[`ADDR_WIDTH-1:0]       exe_mem_addr_o;
    wire                        exe_mem_we_o;
    wire[`DATA_WIDTH-1:0]       exe_mem_data_o;
    wire[3:0]                   exe_mem_op_o;
    wire                        exe_csr_we_o;
    wire[`CSR_ADDR_WIDTH-1:0]   exe_csr_waddr_o;
    wire[`DATA_WIDTH-1:0]       csr_csr_wdata_o;
    wire[`DATA_WIDTH-1:0]       exe_exception_o;
    wire[`ADDR_WIDTH-1:0]       exe_exception_pc_o;
    wire[`ADDR_WIDTH-1:0]       exe_jump_addr_o;
    wire                        exe_jump_enable_o;

    // --- EXE/MEM -> MEM Stage ---
    wire[`RADDR_WIDTH-1:0]      exe_mem_reg_waddr_o;
    wire                        exe_mem_reg_we_o;
    wire[`RDATA_WIDTH-1:0]      exe_mem_reg_wdata_o;
    wire[`ADDR_WIDTH-1:0]       exe_mem_mem_addr_o;
    wire                        exe_mem_mem_we_o;
    wire[`DATA_WIDTH-1:0]       exe_mem_mem_data_o;
    wire[3:0]                   exe_mem_mem_op_o;
    wire                        exe_mem_csr_we_o;
    wire[`CSR_ADDR_WIDTH-1:0]   exe_mem_csr_waddr_o;
    wire[`DATA_WIDTH-1:0]       csr_mem_csr_wdata_o;
    wire[`DATA_WIDTH-1:0]       exe_mem_exception_o;
    wire[`ADDR_WIDTH-1:0]       exe_mem_exception_pc_o;

    // --- MEM Stage & MEM/WB Pipeline ---
    wire[`RADDR_WIDTH-1:0]      mem_reg_waddr_o;
    wire                        mem_reg_we_o;
    wire[`RDATA_WIDTH-1:0]      mem_reg_wdata_o;
    wire                        mem_csr_we_o;
    wire[`CSR_ADDR_WIDTH-1:0]   mem_csr_waddr_o;
    wire[`DATA_WIDTH-1:0]       mem_csr_wdata_o;
    wire[`DATA_WIDTH-1:0]       mem_exception_o;
    wire[`ADDR_WIDTH-1:0]       mem_exception_pc_o;

    // --- MEM/WB -> WB (Regfile & CSR Write-Back) ---
    wire[`RADDR_WIDTH-1:0]      mem_wb_reg_waddr_o;
    wire                        mem_wb_reg_we_o;
    wire[`RDATA_WIDTH-1:0]      mem_wb_reg_wdata_o;
    wire                        mem_wb_csr_we_o;
    wire[`CSR_ADDR_WIDTH-1:0]   mem_wb_csr_waddr_o;
    wire[`DATA_WIDTH-1:0]       mem_wb_csr_rdata_o;

    // --- Pipeline Control (Stall & Flush) ---
    /* verilator lint_off UNUSEDSIGNAL */
    wire[5:0]                   crtl_stall_o;
    /* verilator lint_on UNUSEDSIGNAL */
    wire                        id_stallreq_o;
    wire                        exe_stallreq_o;
    wire                        pre_inst_is_load;
    wire                        ctrl_flush_jump_o;
    wire                        ctrl_flush_int_o;
    wire                        ctrl_flush_fetch_o;
    wire[`ADDR_WIDTH-1:0]       ctrl_new_pc_o;

    // --- CSR, Interrupt, Timer & PLIC ---
    wire                        timer_irq;
    wire                        clint_timer_irq;
    wire                        clint_software_irq;
    wire                        plic_ext_irq;
    wire[8:1]                   plic_irq_sources;
    wire                        csr_mstatus_ie_o;
    wire                        csr_mie_external_o;
    wire                        csr_mie_timer_o;
    wire                        csr_mie_software_o;
    wire                        csr_mip_external_o;
    wire                        csr_mip_timer_o;
    wire                        csr_mip_software_o;
    wire[`DATA_WIDTH-1:0]       csr_mtvec_o;
    wire[`DATA_WIDTH-1:0]       csr_mepc_o;
    wire                        interrupt_type_o;
    wire                        interrupt_cause_we_o;
    wire[3:0]                   interrupt_trap_cause_o;
    wire                        interrupt_epc_we_o;
    wire[`DATA_WIDTH-1:0]       interrupt_epc_o;
    wire                        interrupt_mstatus_ie_clear_o;
    wire                        interrupt_mstatus_ie_set_o;
    wire                        interrupt_flush_o;
    wire[`DATA_WIDTH-1:0]       interrupt_new_pc_o;

    // GPIO + UART + I2C
    wire i2c_scl_o, i2c_scl_oen;
    wire i2c_sda_o, i2c_sda_oen;
    wire i2c_scl_bus = i2c_scl_oen ? 1'b1 : i2c_scl_o;
    wire i2c_sda_bus = (i2c_sda_oen ? 1'b1 : i2c_sda_o) & i2c_slave_sda_i;
    assign i2c_scl_bus_o = i2c_scl_bus;
    assign i2c_sda_bus_o = i2c_sda_bus;

    // --- Top-Level & System Status Outputs ---
    assign pc_o = pc_wire;
    assign halt_o = mem_halt_o | console_halt_o;

    // --- Pipeline Hazard & Fetch Control ---
    assign pre_inst_is_load = (id_exe_inst_o[6:0] == `INST_TYPE_L);
    assign core_ram_ce_o = (core_ram_w_request_o || (exe_mem_mem_op_o != 4'b0));
    assign ctrl_flush_fetch_o = ctrl_flush_jump_o | ctrl_flush_int_o;
    assign rom_addr_i = (ctrl_flush_jump_o | ctrl_flush_int_o) ? ctrl_new_pc_o : pc_wire;
    assign is_bootrom_if = ((rom_addr_i & 32'hFFFFF000) == 32'h10000000);
    assign if_inst_o = is_bootrom_if_q ? bootrom_inst_o : ram_inst_o;
    assign if_inst_valid = is_bootrom_if_q ? bootrom_inst_valid_q : ram_inst_valid_o;
    assign if_inst_addr = is_bootrom_if_q ? if_inst_addr_o : ram_inst_addr_o;

    // --- Merge I-Cache/D-Cache freeze requests and decode fence.i ---
    assign mem_stallreq = icache_stallreq | dcache_stallreq;
    assign is_fence_i = (id_exe_inst_o[6:0] == 7'b0001111) && (id_exe_inst_o[14:12] == 3'b001);

    // --- System Bus Host & Device Connections (by dcache) ---
    assign host_req[`HOST_CORE_PORT] = dcache_bus_req;
    assign host_addr[`HOST_CORE_PORT] = dcache_bus_addr;
    assign host_we[`HOST_CORE_PORT] = dcache_bus_we;
    assign host_wdata[`HOST_CORE_PORT] = dcache_bus_wdata;
    assign device_rdata[`DEV_CONSOLE] = 32'h0; // Console is write-only

    // --- PLIC Interrupt Sources ---
    //assign plic_irq_sources[1] = timer_irq;
    //assign plic_irq_sources[8:2] = 7'b0;

    // --- Memory-Mapped I/O Address Configuration ---
    assign cfg_device_addr_base[`DEV_RAM] = 32'h00000000;
    assign cfg_device_addr_mask[`DEV_RAM] = 32'h7FF00000;
    assign cfg_device_addr_base[`DEV_CONSOLE] = 32'h00200000;
    assign cfg_device_addr_mask[`DEV_CONSOLE] = 32'hFFFFFF00;
    assign cfg_device_addr_base[`DEV_TIMER] = 32'h00300000;
    assign cfg_device_addr_mask[`DEV_TIMER] = 32'hFFFFFF00;
    assign cfg_device_addr_base[`DEV_CLINT] = 32'h02000000;
    assign cfg_device_addr_mask[`DEV_CLINT] = 32'hFFFF0000;
    assign cfg_device_addr_base[`DEV_BOOTROM] = 32'h10000000;
    assign cfg_device_addr_mask[`DEV_BOOTROM] = ~32'h00000FFF;
    assign cfg_device_addr_base[`DEV_PLIC] = 32'h0C000000;
    assign cfg_device_addr_mask[`DEV_PLIC] = ~32'h003FFFFF;

    // --- GPIO + UART + I2C ---
    assign cfg_device_addr_base[`DEV_APB] = 32'h20000000;
    assign cfg_device_addr_mask[`DEV_APB] = 32'hFFFF0000;
    wire uart_irq, gpio_irq, i2c_irq;
    assign plic_irq_sources[1] = timer_irq;
    assign plic_irq_sources[2] = uart_irq;
    assign plic_irq_sources[3] = gpio_irq;
    assign plic_irq_sources[4] = i2c_irq;
    assign plic_irq_sources[8:5] = 4'b0;
    wire apb_data_ready;
    wire bus_data_ready = device_req[`DEV_RAM] ? dpram_data_ready : device_req[`DEV_APB] ? apb_data_ready : 1'b1;
    
    always @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            if_inst_addr_o       <= `ZERO;
            is_bootrom_if_q      <= 1'b1;
            bootrom_inst_valid_q <= 1'b0;
        end else if (crtl_stall_o[0] == `NOSTOP) begin
            if_inst_addr_o       <= rom_addr_i;
            is_bootrom_if_q      <= is_bootrom_if;
            bootrom_inst_valid_q <= ce_wire && is_bootrom_if;
        end
    end

    pc_reg pc_reg0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .stall_i(crtl_stall_o[0]),
        .flush_jump_i(ctrl_flush_jump_o),
        .flush_int_i(ctrl_flush_int_o),
        .new_pc_i(ctrl_new_pc_o),
        .pred_taken_i(bp_pred_taken),
        .pred_target_i(bp_pred_target),
        .pc_o(pc_wire),
        .ce_o(ce_wire)
    );
    branch_predictor #(
        .ENTRIES(64),
        .INDEX_BITS(6)
    ) bp0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .if_pc_i(rom_addr_i),
        .pred_taken_o(bp_pred_taken),
        .pred_target_o(bp_pred_target),
        .inst_pc_i(if_inst_addr),
        .inst_pred_taken_o(inst_pred_taken),
        .inst_pred_target_o(inst_pred_target),
        .exe_is_bj_i(exe_bp_update_en),
        .exe_is_jalr_i(id_exe_inst_o[6:0] == `INST_TYPE_JALR),
        .exe_pc_i(id_exe_inst_addr_o),
        .exe_actual_taken_i(exe_bp_actual_taken),
        .exe_actual_target_i(exe_bp_actual_target)
    );
    if_id if_id0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .stall_i(crtl_stall_o[2:1]),
        .fetch_pending_i(if_inst_valid &&
                         (if_inst_addr != if_id_inst_addr_o)),
        .flush_jump_i(ctrl_flush_fetch_o),
        .redirect_valid_i(ctrl_flush_jump_o | ctrl_flush_int_o),
        .redirect_target_i(ctrl_new_pc_o),
        .inst_addr_i(if_inst_addr),
        .inst_i(if_inst_o),
        .inst_valid_i(if_inst_valid),
        .pred_taken_i(inst_pred_taken),
        .pred_target_i(inst_pred_target),
        .inst_addr_o(if_id_inst_addr_o),
        .inst_o(if_id_inst_o),
        .pred_taken_o(if_id_pred_taken_o),
        .pred_target_o(if_id_pred_target_o)
    );
    id id0 (
        .rst_i(rst_i),
        .inst_addr_i(if_id_inst_addr_o),
        .inst_i(if_id_inst_o),
        .reg1_rdata_i(reg1_data_o),
        .reg2_rdata_i(reg2_data_o),
        // Data Forwarding Inputs
        .exe_reg_waddr_i(exe_reg_waddr_o),
        .exe_reg_wdata_i(exe_reg_wdata_o),
        .exe_reg_we_i(exe_reg_we_o),
        .mem_reg_waddr_i(mem_reg_waddr_o),
        .mem_reg_wdata_i(mem_reg_wdata_o),
        .mem_reg_we_i(mem_reg_we_o),
        .exe_rd_i(id_exe_reg_waddr_o),
        .pre_inst_is_load_i(pre_inst_is_load),
        // Decoder Outputs
        .reg1_raddr_o(id_reg1_addr_o),
        .reg2_raddr_o(id_reg2_addr_o),
        .reg1_re_o(id_reg1_re_o),
        .reg2_re_o(id_reg2_re_o),
        .inst_o(id_inst_o),
        .op1_o(id_op1_o),
        .op2_o(id_op2_o),
        .reg_we_o(id_reg_we_o),
        .reg_waddr_o(id_reg_waddr_o),
        .stallreq_o(id_stallreq_o),
        .csr_we_o(id_csr_we_o),
        .csr_addr_o(id_csr_addr_o),
        .exception_o(id_exception_o),
        .exception_pc_o(id_exception_pc_o)
    );
    regfile regfile0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .we_i(mem_wb_reg_we_o),
        .waddr_i(mem_wb_reg_waddr_o),
        .wdata_i(mem_wb_reg_wdata_o),
        .re1_i(id_reg1_re_o),
        .raddr1_i(id_reg1_addr_o),
        .rdata1_o(reg1_data_o),
        .re2_i(id_reg2_re_o),
        .raddr2_i(id_reg2_addr_o),
        .rdata2_o(reg2_data_o)
    );
    id_exe id_exe0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .stall_i(crtl_stall_o[3:2]),
        .flush_jump_i(ctrl_flush_fetch_o),
        .inst_i(id_inst_o),
        .inst_addr_i(if_id_inst_addr_o),
        .op1_i(id_op1_o),
        .op2_i(id_op2_o),
        .reg_we_i(id_reg_we_o),
        .reg_waddr_i(id_reg_waddr_o),
        .pred_taken_i(if_id_pred_taken_o),
        .pred_target_i(if_id_pred_target_o),
        .inst_o(id_exe_inst_o),
        .inst_addr_o(id_exe_inst_addr_o),
        .op1_o(id_exe_op1_o),
        .op2_o(id_exe_op2_o),
        .reg_we_o(id_exe_reg_we_o),
        .reg_waddr_o(id_exe_reg_waddr_o),
        .pred_taken_o(id_exe_pred_taken_o),
        .pred_target_o(id_exe_pred_target_o),
        .csr_we_i(id_csr_we_o),
        .csr_addr_i(id_csr_addr_o),
        .csr_we_o(id_exe_csr_we_o),
        .csr_addr_o(id_exe_csr_addr_o),
        .exception_i(id_exception_o),
        .exception_o(id_exe_exception_o),
        .exception_pc_i(id_exception_pc_o),
        .exception_pc_o(id_exe_exception_pc_o)
    );
    exe exe0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .op1_i(id_exe_op1_o),
        .op2_i(id_exe_op2_o),
        .reg_we_i(id_exe_reg_we_o),
        .reg_waddr_i(id_exe_reg_waddr_o),
        .inst_i(id_exe_inst_o),
        .inst_addr_i(id_exe_inst_addr_o),
        .pred_taken_i(id_exe_pred_taken_o),
        .pred_target_i(id_exe_pred_target_o),
        .reg_waddr_o(exe_reg_waddr_o),
        .reg_we_o(exe_reg_we_o),
        .reg_wdata_o(exe_reg_wdata_o),
        .mem_addr_o(exe_mem_addr_o),
        .mem_we_o(exe_mem_we_o),
        .mem_data_o(exe_mem_data_o),
        .mem_op_o(exe_mem_op_o),
        .jump_addr_o(exe_jump_addr_o),
        .jump_enable_o(exe_jump_enable_o),
        .stallreq_o(exe_stallreq_o),
        .bp_update_en_o(exe_bp_update_en),
        .bp_actual_taken_o(exe_bp_actual_taken),
        .bp_actual_target_o(exe_bp_actual_target),
        .csr_we_i(id_exe_csr_we_o),
        .csr_addr_i(id_exe_csr_addr_o),
        .csr_raddr_o(exe_csr_raddr_o),
        .csr_rdata_i(csr_rdata_o),
        .mem_csr_we_i(mem_csr_we_o),
        .mem_csr_waddr_i(mem_csr_waddr_o),
        .mem_csr_wdata_i(mem_csr_wdata_o),
        .csr_we_o(exe_csr_we_o),
        .csr_waddr_o(exe_csr_waddr_o),
        .csr_wdata_o(csr_csr_wdata_o),
        .exception_i(id_exe_exception_o),
        .exception_o(exe_exception_o),
        .exception_pc_i(id_exe_exception_pc_o),
        .exception_pc_o(exe_exception_pc_o)
    );
    exe_mem exe_mem0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .stall_i(crtl_stall_o[4]),
        .reg_waddr_i(exe_reg_waddr_o),
        .reg_we_i(exe_reg_we_o),
        .reg_wdata_i(exe_reg_wdata_o),
        .mem_addr_i(exe_mem_addr_o),
        .mem_we_i(exe_mem_we_o),
        .mem_data_i(exe_mem_data_o),
        .mem_op_i(exe_mem_op_o),
        .reg_waddr_o(exe_mem_reg_waddr_o),
        .reg_we_o(exe_mem_reg_we_o),
        .reg_wdata_o(exe_mem_reg_wdata_o),
        .mem_addr_o(exe_mem_mem_addr_o),
        .mem_we_o(exe_mem_mem_we_o),
        .mem_data_o(exe_mem_mem_data_o),
        .mem_op_o(exe_mem_mem_op_o),
        .csr_we_i(exe_csr_we_o),
        .csr_waddr_i(exe_csr_waddr_o),
        .csr_wdata_i(csr_csr_wdata_o),
        .csr_we_o(exe_mem_csr_we_o),
        .csr_waddr_o(exe_mem_csr_waddr_o),
        .csr_wdata_o(csr_mem_csr_wdata_o),
        .exception_i(exe_exception_o),
        .exception_o(exe_mem_exception_o),
        .exception_pc_i(exe_exception_pc_o),
        .exception_pc_o(exe_mem_exception_pc_o)
    );
    mem mem0 (
        .rst_i(rst_i),
        .reg_waddr_i(exe_mem_reg_waddr_o),
        .reg_we_i(exe_mem_reg_we_o),
        .reg_wdata_i(exe_mem_reg_wdata_o),
        .mem_addr_i(exe_mem_mem_addr_o),
        .mem_we_i(exe_mem_mem_we_o),
        .mem_data_i(exe_mem_mem_data_o),
        .mem_op_i(exe_mem_mem_op_o),
        .ram_data_i(core_ram_data_i),
        .ram_addr_o(core_ram_addr_o),
        .ram_w_request_o(core_ram_w_request_o),
        .ram_data_o(core_ram_data_o),
        .reg_waddr_o(mem_reg_waddr_o),
        .reg_we_o(mem_reg_we_o),
        .reg_wdata_o(mem_reg_wdata_o),
        .halt_o(mem_halt_o),
        .csr_we_i(exe_mem_csr_we_o),
        .csr_waddr_i(exe_mem_csr_waddr_o),
        .csr_wdata_i(csr_mem_csr_wdata_o),
        .csr_we_o(mem_csr_we_o),
        .csr_waddr_o(mem_csr_waddr_o),
        .csr_wdata_o(mem_csr_wdata_o),
        .exception_i(exe_mem_exception_o),
        .exception_o(mem_exception_o),
        .exception_pc_i(exe_mem_exception_pc_o),
        .exception_pc_o(mem_exception_pc_o)
    );
    mem_wb mem_wb0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .stall_i(crtl_stall_o[5]),
        .reg_waddr_i(mem_reg_waddr_o),
        .reg_we_i(mem_reg_we_o),
        .reg_wdata_i(mem_reg_wdata_o),
        .reg_waddr_o(mem_wb_reg_waddr_o),
        .reg_we_o(mem_wb_reg_we_o),
        .reg_wdata_o(mem_wb_reg_wdata_o),
        .csr_we_i(mem_csr_we_o),
        .csr_waddr_i(mem_csr_waddr_o),
        .csr_wdata_i(mem_csr_wdata_o),
        .csr_we_o(mem_wb_csr_we_o),
        .csr_waddr_o(mem_wb_csr_waddr_o),
        .csr_wdata_o(mem_wb_csr_rdata_o)
    );
    pipe_crtl pipe_crtl0 (
        .rst_i(rst_i),
        .stallreq_from_id_i(id_stallreq_o),
        .stallreq_from_exe_i(exe_stallreq_o),
        .stallreq_from_mem_i(mem_stallreq),
        .jump_en_i(exe_jump_enable_o),
        .jump_addr_i(exe_jump_addr_o),
        .int_en_i(interrupt_flush_o),
        .isr_pc_i(interrupt_new_pc_o),
        .stall_o(crtl_stall_o),
        .flush_jump_o(ctrl_flush_jump_o),
        .flush_int_o(ctrl_flush_int_o),
        .new_pc_o(ctrl_new_pc_o)
    );
    interrupt_ctrl interrupt_ctrl0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .exception_i(mem_exception_o),
        .pc_i(pc_wire),
        .exception_pc_i(mem_exception_pc_o + 32'd4),
        .mstatus_ie_i(csr_mstatus_ie_o),
        .mie_external_i(csr_mie_external_o),
        .mie_timer_i(csr_mie_timer_o),
        .mie_sw_i(csr_mie_software_o),
        .mip_external_i(csr_mip_external_o),
        .mip_timer_i(csr_mip_timer_o),
        .mip_sw_i(csr_mip_software_o),
        .mtvec_i(csr_mtvec_o),
        .epc_i(csr_mepc_o),
        .interrupt_type_o(interrupt_type_o),
        .cause_we_o(interrupt_cause_we_o),
        .trap_cause_o(interrupt_trap_cause_o),
        .epc_we_o(interrupt_epc_we_o),
        .epc_o(interrupt_epc_o),
        .mstatus_ie_clear_o(interrupt_mstatus_ie_clear_o),
        .mstatus_ie_set_o(interrupt_mstatus_ie_set_o),
        .flush_o(interrupt_flush_o),
        .new_pc_o(interrupt_new_pc_o)
    );
    csr csr0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .raddr_i(exe_csr_raddr_o),
        .rdata_o(csr_rdata_o),
        .we_i(mem_wb_csr_we_o),
        .waddr_i(mem_wb_csr_waddr_o),
        .wdata_i(mem_wb_csr_rdata_o),
        .instret_incr_i(1'b0),
        .irq_timer_i(clint_timer_irq),
        .irq_software_i(clint_software_irq),
        .irq_external_i(plic_ext_irq),
        .mstatus_ie_o(csr_mstatus_ie_o),
        .mie_external_o(csr_mie_external_o),
        .mie_timer_o(csr_mie_timer_o),
        .mie_software_o(csr_mie_software_o),
        .mip_external_o(csr_mip_external_o),
        .mip_timer_o(csr_mip_timer_o),
        .mip_software_o(csr_mip_software_o),
        .mtvec_o(csr_mtvec_o),
        .mepc_o(csr_mepc_o),
        .interrupt_type_i(interrupt_type_o),
        .cause_we_i(interrupt_cause_we_o),
        .cause_i(interrupt_trap_cause_o),
        .epc_we_i(interrupt_epc_we_o),
        .epc_i(interrupt_epc_o),
        .mstatus_ie_clear_i(interrupt_mstatus_ie_clear_o),
        .mstatus_ie_set_i(interrupt_mstatus_ie_set_o)
    );
    icache #(
        .NUM_LINES(256),
        .INDEX_BITS(8),
        .OFFSET_BITS(4)
    ) icache0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .flush_i(is_fence_i),
        .pipe_stall_i(crtl_stall_o[0]),
        .ce_i(ce_wire && !is_bootrom_if_q && !ctrl_flush_fetch_o),
        .addr_i(if_inst_addr_o),
        .inst_o(ram_inst_o),
        .inst_addr_o(ram_inst_addr_o),
        .inst_valid_o(ram_inst_valid_o),
        .stallreq_o(icache_stallreq),
        .mem_ce_o(icache_mem_ce),
        .mem_addr_o(icache_mem_addr),
        .mem_data_i(dpram_inst_data),
        .mem_ready_i(dpram_inst_ready)
    );
    dcache #(
        .NUM_LINES(256),
        .INDEX_BITS(8),
        .OFFSET_BITS(4)
    ) dcache0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipe_stall_i(crtl_stall_o[4]),
        .ce_i(core_ram_ce_o),
        .we_i(core_ram_w_request_o),
        .mem_op_i(exe_mem_mem_op_o),
        .addr_i(core_ram_addr_o),
        .wdata_i(core_ram_data_o),
        .rdata_o(core_ram_data_i),
        .stallreq_o(dcache_stallreq),
        .bus_req_o(dcache_bus_req),
        .bus_we_o(dcache_bus_we),
        .bus_mem_op_o(dcache_bus_mem_op),
        .bus_addr_o(dcache_bus_addr),
        .bus_wdata_o(dcache_bus_wdata),
        .bus_rdata_i(host_rdata[`HOST_CORE_PORT]),
        .bus_ready_i(bus_data_ready)
    );
    bus #(
        .NrDevices(NrDevices),
        .NrHosts(NrHosts),
        .DataWidth(`DATA_WIDTH),
        .AddressWidth(`ADDR_WIDTH)
    ) u_bus (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .host_req_i(host_req),
        .host_gnt_o(host_gnt),
        .host_addr_i(host_addr),
        .host_we_i(host_we),
        .host_wdata_i(host_wdata),
        .host_rdata_o(host_rdata),
        .device_req_o(device_req),
        .device_addr_o(device_addr),
        .device_we_o(device_we),
        .device_wdata_o(device_wdata),
        .device_rdata_i(device_rdata),
        .cfg_device_addr_base(cfg_device_addr_base),
        .cfg_device_addr_mask(cfg_device_addr_mask)
    );
    dpram #(
        .RAM_SIZE(MemSize),
        .RAM_ADDR_WIDTH(MemAddrWidth)
    ) dpram0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .ce_i(device_req[`DEV_RAM]),
        .data_ready_o(dpram_data_ready),
        .addr_i(device_addr[`DEV_RAM]),
        .we_i(device_we[`DEV_RAM]),
        .data_i(device_wdata[`DEV_RAM]),
        .data_o(device_rdata[`DEV_RAM]),
        .mem_op_i(dcache_bus_mem_op),
        .inst_ce_i(icache_mem_ce),
        .pc_i(icache_mem_addr),
        .inst_o(dpram_inst_data),
        .inst_ready_o(dpram_inst_ready)
    );
    boot_rom #(
        .ROM_SIZE(4096),
        .ROM_ADDR_WIDTH(12)
    ) boot_rom0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .ce_i(device_req[`DEV_BOOTROM]),
        .addr_i(device_addr[`DEV_BOOTROM]),
        .data_o(device_rdata[`DEV_BOOTROM]),
        .inst_ce_i(ce_wire && (crtl_stall_o[0] == `NOSTOP) && is_bootrom_if),
        .pc_i(rom_addr_i),
        .inst_o(bootrom_inst_o)
    );
    console #(
        .LogName("./log/console.log")
    ) console0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .req_i(device_req[`DEV_CONSOLE]),
        .we_i(device_we[`DEV_CONSOLE]),
        .addr_i(device_addr[`DEV_CONSOLE]),
        .wdata_i(device_wdata[`DEV_CONSOLE]),
        .halt_o(console_halt_o)
    );
    timer timer0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .req_i(device_req[`DEV_TIMER]),
        .we_i(device_we[`DEV_TIMER]),
        .addr_i(device_addr[`DEV_TIMER]),
        .wdata_i(device_wdata[`DEV_TIMER]),
        .rdata_o(device_rdata[`DEV_TIMER]),
        .irq_o(timer_irq)
    );
    clint clint0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .req_i(device_req[`DEV_CLINT]),
        .we_i(device_we[`DEV_CLINT]),
        .addr_i(device_addr[`DEV_CLINT]),
        .data_i(device_wdata[`DEV_CLINT]),
        .data_o(device_rdata[`DEV_CLINT]),
        .timer_irq_o(clint_timer_irq),
        .software_irq_o(clint_software_irq)
    );
    plic #(
        .NUM_SOURCES(8)
    ) plic0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .req_i(device_req[`DEV_PLIC]),
        .we_i(device_we[`DEV_PLIC]),
        .addr_i(device_addr[`DEV_PLIC]),
        .wdata_i(device_wdata[`DEV_PLIC]),
        .rdata_o(device_rdata[`DEV_PLIC]),
        .irq_sources_i(plic_irq_sources),
        .eip_o(plic_ext_irq)
    );
    apb_subsystem apb_sub0 (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .req_i(device_req[`DEV_APB]),
        .we_i(device_we[`DEV_APB]),
        .addr_i(device_addr[`DEV_APB]),
        .wdata_i(device_wdata[`DEV_APB]),
        .rdata_o(device_rdata[`DEV_APB]),
        .ready_o(apb_data_ready),
        .uart_irq_o(uart_irq),
        .gpio_irq_o(gpio_irq),
        .i2c_irq_o(i2c_irq),
        .uart_tx_o(uart_tx_o),
        .uart_rx_i(uart_rx_i),
        .gpio_in_i(gpio_in_i),
        .gpio_out_o(gpio_out_o),
        .gpio_dir_o(gpio_dir_o),
        .i2c_scl_i(i2c_scl_bus),
        .i2c_scl_o(i2c_scl_o),
        .i2c_scl_oen_o(i2c_scl_oen),
        .i2c_sda_i(i2c_sda_bus),
        .i2c_sda_o(i2c_sda_o),
        .i2c_sda_oen_o(i2c_sda_oen)
    );
endmodule
