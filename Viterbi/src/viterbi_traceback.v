`timescale 1ns/1ps
`default_nettype none

// Survivor memory and eight-step traceback for the fixed K=3 decoder.
// State = {newest_bit, older_bit}; survivor_select stores the predecessor's
// older bit. Each frame writes all eight entries before asserting tb_start.
module viterbi_traceback (
    input  wire clk,
    input  wire rstn,
    input  wire survivor_we,
    input  wire [2:0] survivor_addr,
    input  wire [3:0] survivor_select,
    input  wire tb_start,
    input  wire [1:0] best_state,
    output wire tb_done,
    output reg [7:0] output_data
);
    reg [3:0] survivor_memory [0:7];
    reg tb_busy;
    reg [1:0] traceback_state;
    reg [2:0] traceback_index;
    reg [7:0] decoded_work;
    reg [7:0] decoded_next;

    wire predecessor_older_bit = survivor_memory[traceback_index][traceback_state];

    // Completion condition for the NEXT rising edge, not a registered result
    // pulse. The controller samples it to publish output_done without adding
    // a cycle or delaying acceptance of the next frame.
    assign tb_done = tb_busy && (traceback_index == 3'd0);

    always @* begin
        decoded_next = decoded_work;
        // Visit the last symbol first and fill output bits 0 through 7.
        // The first information bit in time ultimately occupies output_data[7].
        decoded_next[3'd7 - traceback_index] = traceback_state[1];
    end

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            tb_busy <= 1'b0;
            traceback_state <= 2'd0;
            traceback_index <= 3'd0;
            decoded_work <= 8'd0;
            output_data <= 8'd0;
            // Survivor RAM needs no reset: every entry is overwritten before
            // traceback, including for the first frame after an aborted frame.
        end else begin
            if (survivor_we)
                survivor_memory[survivor_addr] <= survivor_select;

            if (tb_start) begin
                tb_busy <= 1'b1;
                traceback_state <= best_state;
                traceback_index <= 3'd7;
                decoded_work <= 8'd0;
            end else if (tb_busy) begin
                decoded_work <= decoded_next;
                traceback_state <= {traceback_state[0], predecessor_older_bit};
                if (traceback_index == 3'd0) begin
                    output_data <= decoded_next;
                    tb_busy <= 1'b0;
                end else begin
                    traceback_index <= traceback_index - 3'd1;
                end
            end
        end
    end
endmodule

`default_nettype wire
