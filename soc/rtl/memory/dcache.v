`include "defines.v"

module dcache #(
    parameter NUM_LINES = 256,
    parameter INDEX_BITS = 8,
    parameter OFFSET_BITS = 4
) (
    input wire                  clk_i,
    input wire                  rst_i,
    input wire                  pipe_stall_i,
    input wire                  ce_i,
    input wire                  we_i,
    input wire[3:0]             mem_op_i,
    input wire[`ADDR_WIDTH-1:0] addr_i,
    input wire[`DATA_WIDTH-1:0] wdata_i,
    output reg[`DATA_WIDTH-1:0] rdata_o,
    output reg                  stallreq_o,
    output reg                  bus_req_o,
    output reg                  bus_we_o,
    output reg[3:0]             bus_mem_op_o,
    output reg[`ADDR_WIDTH-1:0] bus_addr_o,
    output reg[`DATA_WIDTH-1:0] bus_wdata_o,
    input wire[`DATA_WIDTH-1:0] bus_rdata_i,
    input wire                  bus_ready_i
);
    localparam TAG_BITS = `ADDR_WIDTH - INDEX_BITS - OFFSET_BITS;
    localparam STATE_IDLE = 3'd0;
    localparam STATE_REFILL = 3'd1;
    localparam STATE_WRITE = 3'd2;
    localparam STATE_WRITE_DONE = 3'd3;
    localparam STATE_MMIO = 3'd4;
    localparam STATE_MMIO_DONE = 3'd5;
    reg[2:0]                state;
    reg[1:0]                refill_cnt;
    /* verilator lint_off UNUSEDSIGNAL */
    reg[`ADDR_WIDTH-1:0]    saved_addr;
    /* verilator lint_on UNUSEDSIGNAL */
    reg[`DATA_WIDTH-1:0]    mmio_rdata_q;
    reg                     valid_mem[0:NUM_LINES-1];
    reg[TAG_BITS-1:0]       tag_mem[0:NUM_LINES-1];
    reg[31:0]               data_mem[0:NUM_LINES-1][0:3];
    wire is_cacheable = (addr_i[31:20] == 12'h000);
    wire[INDEX_BITS-1:0] req_index = addr_i[INDEX_BITS+OFFSET_BITS-1:OFFSET_BITS];
    wire[TAG_BITS-1:0] req_tag = addr_i[`ADDR_WIDTH-1:INDEX_BITS+OFFSET_BITS];
    wire[1:0] req_word = addr_i[3:2];
    wire[1:0] req_byte = addr_i[1:0];
    wire cache_hit = valid_mem[req_index] && (tag_mem[req_index] == req_tag);
    wire[31:0] raw_word = data_mem[req_index][req_word];
    wire[31:0] shifted_rdata = (req_byte == 2'd0) ? raw_word :
                               (req_byte == 2'd1) ? {8'b0, raw_word[31:8]} :
                               (req_byte == 2'd2) ? {16'b0, raw_word[31:16]} :
                                                    {24'b0, raw_word[31:24]};
    wire[INDEX_BITS-1:0] saved_index = saved_addr[INDEX_BITS+OFFSET_BITS-1:OFFSET_BITS];
    wire[TAG_BITS-1:0] saved_tag = saved_addr[`ADDR_WIDTH-1:INDEX_BITS+OFFSET_BITS];
    reg[31:0]               updated_word;
    always @(*) begin
        rdata_o = `ZERO;
        stallreq_o = 1'b0;
        bus_req_o = 1'b0;
        bus_we_o = 1'b0;
        bus_mem_op_o = mem_op_i;
        bus_addr_o = addr_i;
        bus_wdata_o = wdata_i;
        case (state)
            STATE_IDLE: begin
                if (ce_i) begin
                    if (!is_cacheable) begin
                        stallreq_o = 1'b1;
                    end else if (!we_i) begin
                        if (cache_hit) begin
                            rdata_o = shifted_rdata;
                            stallreq_o = 1'b0;
                        end else begin
                            stallreq_o = 1'b1;
                        end
                    end else begin
                        stallreq_o = 1'b1;
                    end
                end
            end
            STATE_REFILL: begin
                stallreq_o = 1'b1;
                bus_req_o = 1'b1;
                bus_we_o = 1'b0;
                bus_mem_op_o = `LW;
                bus_addr_o = {saved_addr[31:4], refill_cnt, 2'b00};
            end
            STATE_WRITE: begin
                stallreq_o = 1'b1;
                bus_req_o = 1'b1;
                bus_we_o = 1'b1;
                bus_mem_op_o = mem_op_i;
                bus_addr_o = addr_i;
                bus_wdata_o = wdata_i;
            end
            STATE_WRITE_DONE: begin
                stallreq_o = 1'b0;
                bus_req_o = 1'b0;
                bus_we_o = 1'b0;
            end
            STATE_MMIO: begin
                stallreq_o = 1'b1;
                bus_req_o = 1'b1;
                bus_we_o = we_i;
                bus_mem_op_o = mem_op_i;
                bus_addr_o = addr_i;
                bus_wdata_o = wdata_i;
            end
            STATE_MMIO_DONE: begin
                rdata_o = mmio_rdata_q;
                stallreq_o = 1'b0;
                bus_req_o = 1'b0;
                bus_we_o = 1'b0;
            end
            default: ;
        endcase
    end
    always @(*) begin
        updated_word = data_mem[req_index][req_word];
        case (mem_op_i)
            `SB: begin
                case (req_byte)
                    2'd0: updated_word[7:0] = wdata_i[7:0];
                    2'd1: updated_word[15:8] = wdata_i[7:0];
                    2'd2: updated_word[23:16] = wdata_i[7:0];
                    2'd3: updated_word[31:24] = wdata_i[7:0];
                endcase
            end
            `SH: begin
                case (req_byte[1])
                    1'b0: updated_word[15:0] = wdata_i[15:0];
                    1'b1: updated_word[31:16] = wdata_i[15:0];
                endcase
            end
            `SW: updated_word = wdata_i;
            default: ;
        endcase
    end
    integer i;
    always @(posedge clk_i) begin
        if (rst_i) begin
            state <= STATE_IDLE;
            refill_cnt <= 2'd0;
            saved_addr <= `ZERO;
            mmio_rdata_q <= `ZERO;
            for (i = 0; i < NUM_LINES; i = i + 1) begin
                valid_mem[i] <= 1'b0;
            end
        end else begin
            case (state)
                STATE_IDLE: begin
                    if (ce_i) begin
                        if (!is_cacheable) begin
                            state <= STATE_MMIO;
                        end else if (!we_i && !cache_hit) begin
                            state <= STATE_REFILL;
                            saved_addr <= addr_i;
                            refill_cnt <= 2'd0;
                        end else if (we_i) begin
                            state <= STATE_WRITE;
                            if (cache_hit) begin
                                data_mem[req_index][req_word] <= updated_word;
                            end
                        end
                    end
                end
                STATE_REFILL: begin
                    if (bus_ready_i) begin
                        data_mem[saved_index][refill_cnt] <= bus_rdata_i;
                        if (refill_cnt == 2'd3) begin
                            valid_mem[saved_index] <= 1'b1;
                            tag_mem[saved_index] <= saved_tag;
                            state <= STATE_IDLE;
                        end else begin
                            refill_cnt <= refill_cnt + 2'd1;
                        end
                    end
                end
                STATE_WRITE: begin
                    if (bus_ready_i) begin
                        state <= STATE_WRITE_DONE;
                    end
                end
                STATE_WRITE_DONE: begin
                    if (!pipe_stall_i) begin
                        state <= STATE_IDLE;
                    end
                end
                STATE_MMIO: begin
                    if (bus_ready_i) begin
                        mmio_rdata_q <= bus_rdata_i;
                        state <= STATE_MMIO_DONE;
                    end
                end
                STATE_MMIO_DONE: begin
                    if (!pipe_stall_i) begin
                        state <= STATE_IDLE;
                    end
                end
                default: state <= STATE_IDLE;
            endcase
        end
    end
endmodule
