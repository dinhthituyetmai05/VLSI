`timescale 1ns/1ps
`default_nettype none

// One add-compare-select element with saturating metrics.
// For K=3, (7,5), eight symbols starting in state 00, the largest finite path
// metric is 5, so finite PM + BM <= 7 and METRIC_WIDTH = 3 never wraps.
// INFINITY = all ones (3'd7). Saturation is an OR of the carry bit into the
// low bits: any sum >= 2**METRIC_WIDTH becomes INFINITY, sums below it pass.
module viterbi_acs #(
    parameter METRIC_WIDTH = 3
) (
    input  wire [METRIC_WIDTH-1:0] predecessor_metric_0,
    input  wire [METRIC_WIDTH-1:0] predecessor_metric_1,
    input  wire [1:0] branch_metric_0,
    input  wire [1:0] branch_metric_1,
    output wire [METRIC_WIDTH-1:0] survivor_metric,
    output wire survivor_select
);
    wire [METRIC_WIDTH:0] sum_0 = {1'b0, predecessor_metric_0} + branch_metric_0;
    wire [METRIC_WIDTH:0] sum_1 = {1'b0, predecessor_metric_1} + branch_metric_1;
    wire [METRIC_WIDTH-1:0] candidate_0 = sum_0[METRIC_WIDTH-1:0] | {METRIC_WIDTH{sum_0[METRIC_WIDTH]}};
    wire [METRIC_WIDTH-1:0] candidate_1 = sum_1[METRIC_WIDTH-1:0] | {METRIC_WIDTH{sum_1[METRIC_WIDTH]}};

    // A tie always selects predecessor 0 (older bit 0), as in the ML reference.
    assign survivor_select = (candidate_1 < candidate_0);
    assign survivor_metric = survivor_select ? candidate_1 : candidate_0;
endmodule

`default_nettype wire
