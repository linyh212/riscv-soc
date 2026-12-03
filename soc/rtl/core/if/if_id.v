`include "defines.v"

module if_id (
    input wire                  clk_i,
    input wire                  rst_i,
    input wire[2:1]             stall_i,
    input wire                  fetch_stall_i,
    input wire                  fetch_pending_i,
    input wire                  flush_jump_i,
    input wire                  redirect_valid_i,
    input wire                  fence_i_i,
    input wire[`ADDR_WIDTH-1:0] redirect_target_i,
    input wire[`ADDR_WIDTH-1:0] inst_addr_i,
    input wire[`DATA_WIDTH-1:0] inst_i,
    input wire                  pred_taken_i,
    input wire[`ADDR_WIDTH-1:0] pred_target_i,
    output reg[`ADDR_WIDTH-1:0] inst_addr_o,
    output reg[`DATA_WIDTH-1:0] inst_o,
    output reg                  pred_taken_o,
    output reg[`ADDR_WIDTH-1:0] pred_target_o
);
    reg fetch_stall_seen;
    reg fetch_pending_valid;
    reg[`ADDR_WIDTH-1:0] fetch_pending_addr;
    reg[`DATA_WIDTH-1:0] fetch_pending_inst;
    reg fetch_pending_pred_taken;
    reg[`ADDR_WIDTH-1:0] fetch_pending_pred_target;

    reg fence_i_pending;
    reg suppress_target_valid;
    reg suppress_target_first_seen;
    reg[`ADDR_WIDTH-1:0] suppress_target_addr;

    always @(posedge clk_i) begin
        if(rst_i == 1'b1) begin
            fetch_stall_seen <= 1'b0;
            fetch_pending_valid <= 1'b0;
            fetch_pending_addr <= `ZERO;
            fetch_pending_inst <= `NOP;
            fetch_pending_pred_taken <= 1'b0;
            fetch_pending_pred_target <= `ZERO;
            fence_i_pending <= 1'b0;
            suppress_target_valid <= 1'b0;
            suppress_target_first_seen <= 1'b0;
            suppress_target_addr <= `ZERO;
            inst_addr_o <= `ZERO;
            inst_o <= `NOP;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end else if(flush_jump_i == 1'b1) begin
            fetch_stall_seen <= 1'b0;
            fetch_pending_valid <= 1'b0;
            if (fence_i_i) begin
                fence_i_pending <= 1'b1;
            end else if (redirect_valid_i && fence_i_pending) begin
                suppress_target_valid <= 1'b1;
                suppress_target_first_seen <= 1'b0;
                suppress_target_addr <= redirect_target_i;
                fence_i_pending <= 1'b0;
            end
            inst_addr_o <= `ZERO;
            inst_o <= `NOP;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end else if(stall_i[1] == `STOP && stall_i[2] == `STOP) begin
            if (fetch_stall_i && !fetch_stall_seen && !fetch_pending_valid && fetch_pending_i) begin
                fetch_pending_valid <= 1'b1;
                fetch_pending_addr <= inst_addr_i;
                fetch_pending_inst <= inst_i;
                fetch_pending_pred_taken <= pred_taken_i;
                fetch_pending_pred_target <= pred_target_i;
            end
            fetch_stall_seen <= fetch_stall_i;
        end else if(stall_i[1] == `STOP && stall_i[2] == `NOSTOP) begin
            fetch_stall_seen <= 1'b0;
            inst_addr_o <= `ZERO;
            inst_o <= `NOP;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end else begin
            fetch_stall_seen <= 1'b0;
            if (fetch_pending_valid) begin
                if (suppress_target_valid && fetch_pending_addr == suppress_target_addr && !suppress_target_first_seen) begin
                    suppress_target_first_seen <= 1'b1;
                    inst_addr_o <= fetch_pending_addr;
                    inst_o <= fetch_pending_inst;
                    pred_taken_o <= fetch_pending_pred_taken;
                    pred_target_o <= fetch_pending_pred_target;
                end else if (suppress_target_valid && fetch_pending_addr == suppress_target_addr) begin
                    suppress_target_valid <= 1'b0;
                    suppress_target_first_seen <= 1'b0;
                    inst_addr_o <= `ZERO;
                    inst_o <= `NOP;
                    pred_taken_o <= 1'b0;
                    pred_target_o <= `ZERO;
                end else begin
                    if (suppress_target_first_seen) begin
                        suppress_target_valid <= 1'b0;
                        suppress_target_first_seen <= 1'b0;
                    end
                    inst_addr_o <= fetch_pending_addr;
                    inst_o <= fetch_pending_inst;
                    pred_taken_o <= fetch_pending_pred_taken;
                    pred_target_o <= fetch_pending_pred_target;
                end
                fetch_pending_valid <= 1'b0;
            end else if (suppress_target_valid && inst_addr_i == suppress_target_addr && suppress_target_first_seen) begin
                suppress_target_valid <= 1'b0;
                suppress_target_first_seen <= 1'b0;
                inst_addr_o <= `ZERO;
                inst_o <= `NOP;
                pred_taken_o <= 1'b0;
                pred_target_o <= `ZERO;
            end else begin
                if (suppress_target_valid && inst_addr_i == suppress_target_addr) begin
                    suppress_target_first_seen <= 1'b1;
                end else if (suppress_target_first_seen) begin
                    suppress_target_valid <= 1'b0;
                    suppress_target_first_seen <= 1'b0;
                end
                inst_addr_o <= inst_addr_i;
                inst_o <= inst_i;
                pred_taken_o <= pred_taken_i;
                pred_target_o <= pred_target_i;
            end
        end
    end
endmodule
