`include "defines.v"

module branch_predictor #(
    parameter ENTRIES = 64,
    parameter INDEX_BITS = 6
) (
    input wire                      clk_i,
    input wire                      rst_i,
    // if
    /* verilator lint_off UNUSEDSIGNAL */
    input wire[`ADDR_WIDTH-1:0]     if_pc_i,
    /* verilator lint_on UNUSEDSIGNAL */
    output wire                     pred_taken_o,
    output wire[`ADDR_WIDTH-1:0]    pred_target_o,
    input wire[`ADDR_WIDTH-1:0]     inst_pc_i,
    output wire                     inst_pred_taken_o,
    output wire[`ADDR_WIDTH-1:0]    inst_pred_target_o,
    // exe
    input wire                      exe_is_bj_i,
    input wire                      exe_is_jalr_i,
    input wire[`ADDR_WIDTH-1:0]     exe_pc_i,
    input wire                      exe_actual_taken_i,
    input wire[`ADDR_WIDTH-1:0]     exe_actual_target_i
);
    localparam TAG_BITS = `ADDR_WIDTH - INDEX_BITS - 2;
    reg                 valid_mem[0:ENTRIES-1];
    reg                 jalr_mem[0:ENTRIES-1];
    reg[TAG_BITS-1:0]   tag_mem[0:ENTRIES-1];
    reg[`ADDR_WIDTH-1:0]    target_mem[0:ENTRIES-1];
    reg[1:0]            bht_mem[0:ENTRIES-1];
    
    wire[INDEX_BITS-1:0] if_idx = if_pc_i[INDEX_BITS+1:2];
    wire[TAG_BITS-1:0] if_tag = if_pc_i[`ADDR_WIDTH-1:INDEX_BITS+2];
    wire hit = valid_mem[if_idx] && (tag_mem[if_idx] == if_tag);
    assign pred_taken_o = hit && bht_mem[if_idx][1] && !jalr_mem[if_idx];
    assign pred_target_o = target_mem[if_idx];

    wire[INDEX_BITS-1:0] inst_idx = inst_pc_i[INDEX_BITS+1:2];
    wire[TAG_BITS-1:0] inst_tag = inst_pc_i[`ADDR_WIDTH-1:INDEX_BITS+2];
    wire inst_hit = valid_mem[inst_idx] && (tag_mem[inst_idx] == inst_tag);
    assign inst_pred_taken_o = inst_hit && bht_mem[inst_idx][1] && !jalr_mem[inst_idx];
    assign inst_pred_target_o = target_mem[inst_idx];

    wire[INDEX_BITS-1:0] exe_idx = exe_pc_i[INDEX_BITS+1:2];
    wire[TAG_BITS-1:0] exe_tag = exe_pc_i[`ADDR_WIDTH-1:INDEX_BITS+2];

    integer i;
    always @(posedge clk_i) begin
        if(rst_i) begin
            for(i = 0; i < ENTRIES; i = i + 1) begin
                valid_mem[i] <= 1'b0;
                jalr_mem[i] <= 1'b0;
                tag_mem[i] <= {TAG_BITS{1'b0}};
                target_mem[i] <= `ZERO;
                bht_mem[i] <= 2'b01;
            end
        end else if (exe_is_bj_i) begin
            valid_mem[exe_idx] <= 1'b1;
            jalr_mem[exe_idx] <= exe_is_jalr_i;
            tag_mem[exe_idx] <= exe_tag;
            target_mem[exe_idx] <= exe_actual_target_i;
            if(exe_actual_taken_i) begin
                if(bht_mem[exe_idx] != 2'b11)
                    bht_mem[exe_idx] <= bht_mem[exe_idx] + 2'b01;
            end else begin
                if(bht_mem[exe_idx] != 2'b00)
                    bht_mem[exe_idx] <= bht_mem[exe_idx] - 2'b01;
            end
        end
    end
endmodule
