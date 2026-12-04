`include "defines.v"

module icache #(
    parameter NUM_LINES = 256,
    parameter INDEX_BITS  = 8,
    parameter OFFSET_BITS = 4
) (
    input wire                  clk_i,
    input wire                  rst_i,
    input wire                  flush_i,
    input wire                  pipe_stall_i,
    input wire                  ce_i,
    input wire[`ADDR_WIDTH-1:0] addr_i,
    output reg[`DATA_WIDTH-1:0] inst_o,
    output reg[`ADDR_WIDTH-1:0] inst_addr_o,
    output reg                  inst_valid_o,
    output wire                 stallreq_o,
    output reg                  mem_ce_o,
    output reg[`ADDR_WIDTH-1:0] mem_addr_o,
    input wire[`DATA_WIDTH-1:0] mem_data_i,
    input wire                  mem_ready_i
);
    localparam TAG_BITS = `ADDR_WIDTH - INDEX_BITS - OFFSET_BITS;
    localparam WORDS_PER_LINE = 1 << (OFFSET_BITS - 2);
    localparam WORD_COUNT_BITS = OFFSET_BITS - 2;
    localparam STATE_IDLE = 1'b0;
    localparam STATE_REFILL = 1'b1;

    reg                         state;
    reg[WORD_COUNT_BITS-1:0]    refill_word_cnt;
    reg[`ADDR_WIDTH-1:0]        miss_addr_reg;
    reg                         valid_mem[0:NUM_LINES-1];
    reg[TAG_BITS-1:0]           tag_mem[0:NUM_LINES-1];
    reg[31:0]                   data_mem[0:NUM_LINES-1][0:WORDS_PER_LINE-1];

    wire[INDEX_BITS-1:0] req_index = addr_i[INDEX_BITS+OFFSET_BITS-1:OFFSET_BITS];
    wire[TAG_BITS-1:0] req_tag = addr_i[`ADDR_WIDTH-1:INDEX_BITS+OFFSET_BITS];
    wire[WORD_COUNT_BITS-1:0] req_offset = addr_i[OFFSET_BITS-1:2];
    wire cache_hit = valid_mem[req_index] && (tag_mem[req_index] == req_tag);
    wire is_miss = (state == STATE_IDLE) && ce_i && !cache_hit && !flush_i;
    assign stallreq_o = (state == STATE_REFILL) || is_miss;

    wire[INDEX_BITS-1:0] miss_index = miss_addr_reg[INDEX_BITS+OFFSET_BITS-1:OFFSET_BITS];
    wire[TAG_BITS-1:0] miss_tag = miss_addr_reg[`ADDR_WIDTH-1:INDEX_BITS+OFFSET_BITS];
    wire[WORD_COUNT_BITS-1:0] miss_offset = miss_addr_reg[OFFSET_BITS-1:2];

    integer i;
    always @(posedge clk_i) begin
        if (rst_i) begin
            state <= STATE_IDLE;
            refill_word_cnt <= {WORD_COUNT_BITS{1'b0}};
            miss_addr_reg <= `ZERO;
            inst_o <= `NOP;
            inst_addr_o <= `ZERO;
            inst_valid_o <= 1'b0;
            mem_ce_o <= 1'b0;
            mem_addr_o <= `ZERO;
            for (i = 0; i < NUM_LINES; i = i + 1) begin
                valid_mem[i] <= 1'b0;
            end
        end else if (flush_i) begin
            for (i = 0; i < NUM_LINES; i = i + 1) begin
                valid_mem[i] <= 1'b0;
            end
            state <= STATE_IDLE;
            inst_o <= `NOP;
            inst_addr_o <= `ZERO;
            inst_valid_o <= 1'b0;
            mem_ce_o <= 1'b0;
        end else begin
            case (state)
                STATE_IDLE: begin
                    if (ce_i) begin
                        if (cache_hit) begin
                            if (!pipe_stall_i) begin
                                inst_o <= data_mem[req_index][req_offset];
                                inst_addr_o <= addr_i;
                                inst_valid_o <= 1'b1;
                            end
                            mem_ce_o <= 1'b0;
                        end else begin
                            state <= STATE_REFILL;
                            refill_word_cnt <= {WORD_COUNT_BITS{1'b0}};
                            miss_addr_reg <= addr_i;
                            inst_valid_o <= 1'b0;
                            mem_ce_o <= 1'b1;
                            mem_addr_o <= {addr_i[31:OFFSET_BITS], {OFFSET_BITS{1'b0}}};
                        end
                    end else begin
                        mem_ce_o <= 1'b0;
                        if (!pipe_stall_i) begin
                            inst_o <= `NOP;
                            inst_addr_o <= addr_i;
                            inst_valid_o <= 1'b0;
                        end
                    end
                end
                STATE_REFILL: begin
                    if (mem_ready_i) begin
                        data_mem[miss_index][refill_word_cnt] <= mem_data_i;
                        if (refill_word_cnt == WORDS_PER_LINE - 1) begin
                            valid_mem[miss_index] <= 1'b1;
                            tag_mem[miss_index] <= miss_tag;
                            state <= STATE_IDLE;
                            mem_ce_o <= 1'b0;
                            inst_o <= (miss_offset == WORDS_PER_LINE - 1) ? mem_data_i : data_mem[miss_index][miss_offset];
                            inst_addr_o <= miss_addr_reg;
                            inst_valid_o <= 1'b1;
                        end else begin
                            refill_word_cnt <= refill_word_cnt + {{(WORD_COUNT_BITS-1){1'b0}}, 1'b1};
                            mem_addr_o <= {miss_addr_reg[31:OFFSET_BITS], (refill_word_cnt + {{(WORD_COUNT_BITS-1){1'b0}}, 1'b1}), 2'b00};
                        end
                    end
                end
            endcase
        end
    end
endmodule
