`timescale 1ns/1ps
`default_nettype none

// Folded ACS: ONE 3-bit ACS evaluates one destination state per cycle.
// State = {newest_bit, older_bit}. Destination {u,a} has predecessors {a,0}
// (pred_metric_0) and {a,1} (pred_metric_1); survivor_select is the
// predecessor's older bit. In-place schedule chosen by viterbi_control:
//
//   sub_state | destination | predecessors | (bm_0, bm_1)
//   ----------+-------------+--------------+-------------
//      0      |     00      |  PM00, PM01  | (d00, d11)
//      1      |     10      |  PM00, PM01  | (d11, d00)
//      2      |     01      |  PM10, PM11  | (d10, d01)
//      3      |     11      |  PM10, PM11  | (d01, d10)
//
// sub_state[1] selects the branch-metric pair, sub_state[0] swaps it.
module viterbi_acs_unit (
    input  wire [2:0] pred_metric_0,
    input  wire [2:0] pred_metric_1,
    input  wire [1:0] distance_00,
    input  wire [1:0] distance_01,
    input  wire [1:0] distance_10,
    input  wire [1:0] distance_11,
    input  wire [1:0] sub_state,
    output wire [2:0] survivor_metric,
    output wire survivor_select
);
    wire [1:0] pair_a = sub_state[1] ? distance_10 : distance_00;
    wire [1:0] pair_b = sub_state[1] ? distance_01 : distance_11;
    wire [1:0] branch_metric_0 = sub_state[0] ? pair_b : pair_a;
    wire [1:0] branch_metric_1 = sub_state[0] ? pair_a : pair_b;

    viterbi_acs #(.METRIC_WIDTH(3)) acs (
        .predecessor_metric_0(pred_metric_0),
        .predecessor_metric_1(pred_metric_1),
        .branch_metric_0(branch_metric_0),
        .branch_metric_1(branch_metric_1),
        .survivor_metric(survivor_metric),
        .survivor_select(survivor_select)
    );
endmodule

`default_nettype wire
