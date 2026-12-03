`include "defines.v"

module exe_type_b_j (
    input wire                      rst_i,
    /* verilator lint_off UNUSEDSIGNAL */
    input wire[`DATA_WIDTH-1:0]     inst_i,
    /* verilator lint_on UNUSEDSIGNAL */
    input wire[`ADDR_WIDTH-1:0]     inst_addr_i,
    input wire[`DATA_WIDTH-1:0]     op1_i,
    input wire[`DATA_WIDTH-1:0]     op2_i,
    /* verilator lint_off UNUSEDSIGNAL */
    input wire                      pred_taken_i,
    input wire[`ADDR_WIDTH-1:0]     pred_target_i,
    /* verilator lint_on UNUSEDSIGNAL */
    output wire[`ADDR_WIDTH-1:0]    jump_addr_o,
    output wire                     jump_enable_o,
    output wire                     bp_update_en_o,
    output wire                     bp_actual_taken_o,
    output wire[`ADDR_WIDTH-1:0]    bp_actual_target_o
);
    wire[6:0] opcode = inst_i[6:0];
    wire[2:0] funct3 = inst_i[14:12];
    wire op1_eq_op2 = (op1_i == op2_i);
    wire op1_lt_op2 = ($signed(op1_i) < $signed(op2_i));
    wire op1_ltu_op2 = (op1_i < op2_i);
    wire[`DATA_WIDTH-1:0] jal_imm = {{12{inst_i[31]}}, inst_i[19:12], inst_i[20], inst_i[30:21], 1'b0};
    wire[`DATA_WIDTH-1:0] jalr_imm = {{20{inst_i[31]}}, inst_i[31:20]};
    wire[`DATA_WIDTH-1:0] b_imm = {{20{inst_i[31]}}, inst_i[7], inst_i[30:25], inst_i[11:8], 1'b0};
    reg[`ADDR_WIDTH-1:0] actual_target;
    reg actual_taken;
    wire is_bj = !rst_i && ((opcode == `INST_TYPE_JAL) || (opcode == `INST_TYPE_JALR) || (opcode == `INST_TYPE_B));
    wire is_fence_i = !rst_i && (opcode == 7'b0001111) && (funct3 == 3'b001);
    wire pred_hit = (pred_taken_i == actual_taken) && (!actual_taken || (pred_target_i == actual_target));

    always @(*) begin
        actual_target = `ZERO;
        actual_taken = 1'b0;
        if(!rst_i) begin
            case (opcode)
            `INST_TYPE_JAL: begin
                actual_target = inst_addr_i + jal_imm;
                actual_taken = 1'b1;
            end
            `INST_TYPE_JALR: begin
                actual_target = (op1_i + jalr_imm) & ~32'h1;
                actual_taken = 1'b1;
            end
            `INST_TYPE_B: begin
                actual_target = inst_addr_i + b_imm;
                case (funct3)
                    `INST_BEQ: actual_taken = op1_eq_op2;
                    `INST_BNE: actual_taken = ~op1_eq_op2;
                    `INST_BLT: actual_taken = op1_lt_op2;
                    `INST_BGE: actual_taken = ~op1_lt_op2;
                    `INST_BLTU: actual_taken = op1_ltu_op2;
                    `INST_BGEU: actual_taken = ~op1_ltu_op2;
                    default: actual_taken = 1'b0;
                endcase
            end
            default: actual_taken = 1'b0;
        endcase
        end
    end

    assign jump_enable_o = is_fence_i ? 1'b1 : (is_bj ? !pred_hit : pred_taken_i);
    assign jump_addr_o = is_fence_i ? (inst_addr_i + 32'd4) : (actual_taken ? actual_target : (inst_addr_i + 32'd4));
    assign bp_update_en_o = is_bj;
    assign bp_actual_taken_o = actual_taken;
    assign bp_actual_target_o = actual_target;
endmodule
