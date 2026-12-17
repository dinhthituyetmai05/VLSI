`timescale 1ns/1ps
`default_nettype none

// Frame sequencing, static input buffer and in-place path-metric registers
// for the folded (one-ACS) K=3 decoder.
//
// Timing from the accepting edge N (IDLE && viterbi_enable):
//   N        : symbol t=0 is resolved here from input_data[15:14];
//              sym_reg <= symbol t=1; input_buf captures input_data[11:0];
//              step_idx <= 7.
//   N+1..N+28: DECODE, symbols t=1..7, four sub_state cycles per symbol.
//              step_idx = 7 (t=1, no survivor write), then 0..5 (t=2..7).
//              sym_reg loads the next symbol on the last sub_state edge.
//   N+29     : SELECT_FINAL_STATE, traceback captures best_state.
//   N+30..N+35: WAIT_TRACEBACK, step_idx = 5 down to 0.
//   N+35     : output_data and output_done commit on the same edge.
//   N+36     : IDLE again; a held viterbi_enable starts the next frame here.
//
// received_symbol comes straight from a register, so the critical path
// (symbol -> BMU -> ACS -> path metric) starts at a flop of this block.
// Path metrics are packed {PM11, PM10, PM01, PM00}; INFINITY = 3'd7.
module viterbi_control (
    input  wire clk,
    input  wire rstn,
    input  wire viterbi_enable,
    input  wire [15:0] input_data,
    input  wire [2:0] acs_metric,
    output wire [1:0] received_symbol,
    output wire [11:0] path_metrics,
    output wire [2:0] pred_metric_0,
    output wire [2:0] pred_metric_1,
    output reg  [1:0] sub_state,
    output wire survivor_we,
    output wire survivor_push,
    output wire tb_start,
    output wire tb_en,
    output wire tb_commit,
    output reg  output_done
);
    localparam [1:0] IDLE = 2'd0, DECODE = 2'd1,
                     SELECT_FINAL_STATE = 2'd2, WAIT_TRACEBACK = 2'd3;
    localparam [2:0] INFINITY = 3'd7;

    reg [1:0] control_state;
    reg [2:0] step_idx;
    // No reset on the datapath registers below: each is written before use.
    reg [2:0] pm00, pm01, pm10, pm11;   // written at acceptance
    reg [2:0] tmp_pm;                   // written at sub_state 0/1
    reg [11:0] input_buf;               // symbols t=2..7, written at acceptance
    reg [1:0] sym_reg;                  // symbol being decoded
    reg [1:0] next_symbol;

    wire in_idle   = (control_state == IDLE);
    wire in_decode = (control_state == DECODE);
    wire accept    = in_idle && viterbi_enable;
    wire tmp_load  = in_decode && !sub_state[1];
    // sub_state is non-zero only in DECODE, so sub_state == 3 implies DECODE.
    wire sym_load  = (sub_state == 2'd3);

    // Symbol t=0 from state 00: distance to codeword 00 and to codeword 11.
    wire s1 = input_data[15];
    wire s0 = input_data[14];
    wire first_x = s1 ^ s0;
    wire [1:0] first_d00 = { s1 &  s0, first_x};
    wire [1:0] first_d11 = {~s1 & ~s0, first_x};

    assign path_metrics  = {pm11, pm10, pm01, pm00};
    // Destinations 00/10 read {PM00, PM01}; destinations 01/11 read {PM10, PM11}.
    assign pred_metric_0 = sub_state[1] ? pm10 : pm00;
    assign pred_metric_1 = sub_state[1] ? pm11 : pm01;
    assign received_symbol = sym_reg;

    // Symbol for the NEXT step: step_idx 7 (t=1) -> t=2, 0 -> t=3, ... 4 -> t=7.
    always @* begin
        case (step_idx)
            3'd7:    next_symbol = input_buf[11:10];
            3'd0:    next_symbol = input_buf[9:8];
            3'd1:    next_symbol = input_buf[7:6];
            3'd2:    next_symbol = input_buf[5:4];
            3'd3:    next_symbol = input_buf[3:2];
            default: next_symbol = input_buf[1:0];
        endcase
    end

    // Survivor rows hold t=2..7 only; t=0 and t=1 survivors are always 0.
    // The traceback keeps them in a stack: push the finished row at the first
    // sub_state of t=3..7 (step_idx 1..5).
    assign survivor_we   = in_decode && (step_idx != 3'd7);
    assign survivor_push = in_decode && (sub_state == 2'd0) &&
                           (step_idx != 3'd7) && (step_idx != 3'd0);
    assign tb_start      = (control_state == SELECT_FINAL_STATE);
    assign tb_en         = (control_state == WAIT_TRACEBACK);
    assign tb_commit     = tb_en && (step_idx == 3'd0);

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            control_state <= IDLE;
            step_idx <= 3'd0;
            sub_state <= 2'd0;
            output_done <= 1'b0;
        end else begin
            // One-cycle pulse on the edge that commits output_data.
            output_done <= tb_commit;
            case (control_state)
                IDLE: begin
                    // Accept one complete frame only in IDLE.
                    if (viterbi_enable) begin
                        step_idx <= 3'd7;
                        control_state <= DECODE;
                    end
                end
                DECODE: begin
                    // sub_state wraps 3 -> 0, so it is always 0 outside DECODE.
                    sub_state <= sub_state + 2'd1;
                    if (sub_state == 2'd3) begin
                        if (step_idx == 3'd5)
                            control_state <= SELECT_FINAL_STATE;
                        else
                            step_idx <= step_idx + 3'd1; // 7 wraps to 0
                    end
                end
                SELECT_FINAL_STATE: begin
                    // step_idx stays 5: the first traceback row.
                    control_state <= WAIT_TRACEBACK;
                end
                default: begin // WAIT_TRACEBACK
                    if (step_idx == 3'd0)
                        control_state <= IDLE;
                    else
                        step_idx <= step_idx - 3'd1;
                end
            endcase
        end
    end

    // Path metrics, updated in place with the schedule 00 -> 10 -> 01 -> 11.
    always @(posedge clk) begin
        if (accept) begin
            pm00 <= {1'b0, first_d00};
            pm01 <= INFINITY;
            pm10 <= {1'b0, first_d11};
            pm11 <= INFINITY;
        end else if (in_decode) begin
            if (sub_state == 2'd1)
                pm00 <= tmp_pm;
            if (sub_state == 2'd2)
                pm01 <= acs_metric;
            if (sub_state == 2'd3) begin
                pm10 <= tmp_pm;
                pm11 <= acs_metric;
            end
        end
    end

    always @(posedge clk) begin
        if (accept)
            input_buf <= input_data[11:0];
    end

    always @(posedge clk) begin
        if (accept)
            sym_reg <= input_data[13:12];
        else if (sym_load)
            sym_reg <= next_symbol;
    end

    always @(posedge clk) begin
        if (tmp_load)
            tmp_pm <= acs_metric;
    end
endmodule

`default_nettype wire
