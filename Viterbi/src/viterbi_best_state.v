`timescale 1ns/1ps
`default_nettype none

// Minimum of four 3-bit path metrics packed {PM11, PM10, PM01, PM00}.
// Balanced comparator tree; equal metrics select the lower state number.
module viterbi_best_state (
    input  wire [11:0] path_metrics,
    output wire [1:0] best_state
);
    wire select_01 = (path_metrics[5:3]  < path_metrics[2:0]);
    wire select_11 = (path_metrics[11:9] < path_metrics[8:6]);
    wire [2:0] minimum_01 = select_01 ? path_metrics[5:3]  : path_metrics[2:0];
    wire [2:0] minimum_23 = select_11 ? path_metrics[11:9] : path_metrics[8:6];

    assign best_state = (minimum_23 < minimum_01)
                      ? {1'b1, select_11} : {1'b0, select_01};
endmodule

`default_nettype wire
