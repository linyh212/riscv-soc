`include "defines.v"

module dpram #(
    parameter RAM_SIZE = 65536,
    parameter RAM_ADDR_WIDTH = 16,
    parameter MEM_LATENCY = 4
)(
    input wire                  clk_i,
    input wire                  rst_i,
    input wire                  ce_i,
    input wire                  we_i,
    input wire[3:0]             mem_op_i,
    /* verilator lint_off UNUSEDSIGNAL */
    input wire[`ADDR_WIDTH-1:0] addr_i,
    /* verilator lint_on UNUSEDSIGNAL */
    input wire[`DATA_WIDTH-1:0] data_i,
    output reg[`DATA_WIDTH-1:0] data_o,
    output wire                 data_ready_o,
    input wire                  inst_ce_i,
    /* verilator lint_off UNUSEDSIGNAL */
    input wire[`ADDR_WIDTH-1:0] pc_i,
    /* verilator lint_on UNUSEDSIGNAL */
    output reg[`DATA_WIDTH-1:0] inst_o,
    output wire                 inst_ready_o
);
    reg[7:0]    mem[0:RAM_SIZE-1];
    wire[RAM_ADDR_WIDTH-1:0] data_addr = addr_i[RAM_ADDR_WIDTH-1:0];
    wire[RAM_ADDR_WIDTH-1:0] inst_addr = {pc_i[RAM_ADDR_WIDTH-1:2], 2'b00};
    // --- Data Port Latency ---
    reg[3:0]    data_cnt;
    assign data_ready_o = ce_i && (data_cnt == (MEM_LATENCY - 1));
    reg[3:0]    inst_cnt;
    reg         inst_ready_r;
    assign inst_ready_o = inst_ready_r;

    always @(posedge clk_i) begin
        if (rst_i || !ce_i || data_cnt == (MEM_LATENCY - 1)) begin
            data_cnt <= 4'd0;
        end else begin
            data_cnt <= data_cnt + 4'd1;
        end
    end

    always @(posedge clk_i) begin
        if((ce_i == 1'b1) && (we_i == `WRITE_ENABLE) && (rst_i == 1'b0)) begin
            case (mem_op_i)
                `SB: mem[data_addr] <= data_i[7:0];
                `SH: begin
                    mem[data_addr] <= data_i[7:0];
                    mem[data_addr+1] <= data_i[15:8];
                end
                `SW: begin
                    mem[data_addr] <= data_i[7:0];
                    mem[data_addr+1] <= data_i[15:8];
                    mem[data_addr+2] <= data_i[23:16];
                    mem[data_addr+3] <= data_i[31:24];
                end
                default: begin
                end
            endcase
        end
    end
    always @(*) begin
        if(rst_i == 1'b1) begin
            data_o = `ZERO;
        end else if(ce_i == 1'b1) begin
            data_o = {mem[data_addr+3], mem[data_addr+2], mem[data_addr+1], mem[data_addr]};
        end else begin
            data_o = `ZERO;
        end
    end
    always @(posedge clk_i) begin
        if(rst_i || !inst_ce_i) begin
            inst_o <= `NOP;
            inst_cnt <= 4'd0;
            inst_ready_r <= 1'b0;
        end else if(inst_cnt == (MEM_LATENCY - 1)) begin
            inst_o <= {mem[inst_addr+3], mem[inst_addr+2], mem[inst_addr+1], mem[inst_addr]};
            inst_cnt <= 4'd0;
            inst_ready_r <= 1'b1;
        end else begin
            inst_cnt <= inst_cnt + 4'd1;
            inst_ready_r <= 1'b0;
        end
    end
// synthesis translate_off
    task writeByte;
        /*verilator public*/
        input integer byte_addr;
        input [7:0] val;
        begin
            if(byte_addr >= 0 && byte_addr < RAM_SIZE) begin
                mem[byte_addr] = val;
            end
        end
    endtask
// synthesis translate_on
endmodule
