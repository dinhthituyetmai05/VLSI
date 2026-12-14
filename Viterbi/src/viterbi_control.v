`timescale 1ns/1ps
`default_nettype none

// Frame sequencing and input/path-metric registers for the K=3 decoder.
// Survivor storage and backward traversal belong to viterbi_traceback.
module viterbi_control (
    input  wire clk,
    input  wire rstn,
    input  wire viterbi_enable,
    input  wire [15:0] input_data,
    input  wire [19:0] next_metrics,
    input  wire tb_done,
    output wire [1:0] received_symbol,
    output reg [19:0] path_metrics,
    output wire survivor_we,
    output wire [2:0] survivor_addr,
    output wire tb_start,
    output reg output_done
);
    localparam [1:0] IDLE = 2'd0, DECODE = 2'd1,
                     SELECT_FINAL_STATE = 2'd2, WAIT_TRACEBACK = 2'd3;
    // Each frame starts in state 00; there are no mandatory tail bits.
    // Packed order is {PM11, PM10, PM01, PM00}; 31 denotes infinity.
    localparam [19:0] INITIAL_METRICS = {5'd31, 5'd31, 5'd31, 5'd0};

    reg [1:0] control_state;
    reg [15:0] encoded_shift;
    reg [2:0] symbol_index;
    assign received_symbol = encoded_shift[15:14];
    assign survivor_we = (control_state == DECODE);
    assign survivor_addr = symbol_index;
    assign tb_start = (control_state == SELECT_FINAL_STATE);

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            control_state <= IDLE;
            encoded_shift <= 16'd0;
            path_metrics <= INITIAL_METRICS;
            symbol_index <= 3'd0;
            output_done <= 1'b0;
        end else begin
            output_done <= 1'b0;
            case (control_state)
                IDLE: begin
                    // Accept one complete frame only in IDLE.
                    if (viterbi_enable) begin
                        encoded_shift <= input_data;
                        path_metrics <= INITIAL_METRICS;
                        symbol_index <= 3'd0;
                        control_state <= DECODE;
                    end
                end
                DECODE: begin
                    path_metrics <= next_metrics;
                    encoded_shift <= {encoded_shift[13:0], 2'b00};
                    if (symbol_index == 3'd7)
                        control_state <= SELECT_FINAL_STATE;
                    else
                        symbol_index <= symbol_index + 3'd1;
                end
                SELECT_FINAL_STATE: begin
                    // tb_start makes the traceback unit capture best_state only
                    // after the eighth metric update has been registered.
                    control_state <= WAIT_TRACEBACK;
                end
                WAIT_TRACEBACK: begin
                    // tb_done is high BEFORE the final traceback edge. Both
                    // output_data and output_done commit on that same edge.
                    if (tb_done) begin
                        output_done <= 1'b1;
                        control_state <= IDLE;
                    end
                end
                default: control_state <= IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
