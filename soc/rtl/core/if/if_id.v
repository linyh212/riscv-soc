`include "defines.v"

module if_id (
    input wire                  clk_i,
    input wire                  rst_i,
    input wire[2:1]             stall_i,
    input wire                  fetch_pending_i,
    input wire                  flush_jump_i,
    input wire                  redirect_valid_i,
    input wire[`ADDR_WIDTH-1:0] redirect_target_i,
    input wire[`ADDR_WIDTH-1:0] inst_addr_i,
    input wire[`DATA_WIDTH-1:0] inst_i,
    input wire                  inst_valid_i,
    input wire                  pred_taken_i,
    input wire[`ADDR_WIDTH-1:0] pred_target_i,
    output reg[`ADDR_WIDTH-1:0] inst_addr_o,
    output reg[`DATA_WIDTH-1:0] inst_o,
    output reg                  pred_taken_o,
    output reg[`ADDR_WIDTH-1:0] pred_target_o
);
    reg fetch_pending_valid;
    reg[`ADDR_WIDTH-1:0] fetch_pending_addr;
    reg[`DATA_WIDTH-1:0] fetch_pending_inst;
    reg fetch_pending_pred_taken;
    reg[`ADDR_WIDTH-1:0] fetch_pending_pred_target;
    reg redirect_pending;
    reg[`ADDR_WIDTH-1:0] redirect_target;

    always @(posedge clk_i) begin
        if (rst_i) begin
            fetch_pending_valid <= 1'b0;
            fetch_pending_addr <= `ZERO;
            fetch_pending_inst <= `NOP;
            fetch_pending_pred_taken <= 1'b0;
            fetch_pending_pred_target <= `ZERO;
            redirect_pending <= 1'b0;
            redirect_target <= `ZERO;
            inst_addr_o <= `ZERO;
            inst_o <= `NOP;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end else if (flush_jump_i) begin
            fetch_pending_valid <= 1'b0;
            redirect_pending <= redirect_valid_i;
            if (redirect_valid_i)
                redirect_target <= redirect_target_i;
            inst_addr_o <= `ZERO;
            inst_o <= `NOP;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end else if (stall_i[1] == `STOP && stall_i[2] == `STOP) begin
            if (!fetch_pending_valid && fetch_pending_i) begin
                fetch_pending_valid <= 1'b1;
                fetch_pending_addr <= inst_addr_i;
                fetch_pending_inst <= inst_i;
                fetch_pending_pred_taken <= pred_taken_i;
                fetch_pending_pred_target <= pred_target_i;
            end
        end else if (stall_i[1] == `STOP && stall_i[2] == `NOSTOP) begin
            inst_addr_o <= `ZERO;
            inst_o <= `NOP;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end else begin
            if (fetch_pending_valid) begin
                fetch_pending_valid <= 1'b0;
                if (!redirect_pending || fetch_pending_addr == redirect_target) begin
                    inst_addr_o <= fetch_pending_addr;
                    inst_o <= fetch_pending_inst;
                    pred_taken_o <= fetch_pending_pred_taken;
                    pred_target_o <= fetch_pending_pred_target;
                    redirect_pending <= 1'b0;
                end else if (inst_valid_i && inst_addr_i == redirect_target) begin
                    inst_addr_o <= inst_addr_i;
                    inst_o <= inst_i;
                    pred_taken_o <= pred_taken_i;
                    pred_target_o <= pred_target_i;
                    redirect_pending <= 1'b0;
                end else begin
                    inst_addr_o <= `ZERO;
                    inst_o <= `NOP;
                    pred_taken_o <= 1'b0;
                    pred_target_o <= `ZERO;
                end
            end else if (redirect_pending) begin
                if (inst_valid_i && inst_addr_i == redirect_target) begin
                    inst_addr_o <= inst_addr_i;
                    inst_o <= inst_i;
                    pred_taken_o <= pred_taken_i;
                    pred_target_o <= pred_target_i;
                    redirect_pending <= 1'b0;
                end else begin
                    inst_addr_o <= `ZERO;
                    inst_o <= `NOP;
                    pred_taken_o <= 1'b0;
                    pred_target_o <= `ZERO;
                end
            end else if (inst_valid_i && inst_addr_i != inst_addr_o) begin
                inst_addr_o <= inst_addr_i;
                inst_o <= inst_i;
                pred_taken_o <= pred_taken_i;
                pred_target_o <= pred_target_i;
            end else begin
                inst_o <= `NOP;
                pred_taken_o <= 1'b0;
                pred_target_o <= `ZERO;
            end
        end
    end
endmodule
