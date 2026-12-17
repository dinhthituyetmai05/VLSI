`timescale 1ns/1ps
`default_nettype none

// Structural top: K=3, rate=1/2, generators (7,5) octal, folded single ACS.
// Exactly five submodules (one layout macro each):
//   control, branch_metrics, acs_unit, final_state_selector, traceback.
// Symbols are read from input_data[15:14] down to input_data[1:0].
// The first recovered information bit is stored in output_data[7].
// Latency: output_done pulses 35 cycles after the accepting edge; the
// minimum frame interval is 36 cycles.
module viterbi_top (
    input  wire clk,
    input  wire rstn,
    input  wire viterbi_enable,
    input  wire [15:0] input_data,
    output wire [7:0] output_data,
    output wire output_done
);
    wire [1:0] received_symbol;
    wire [1:0] distance_00, distance_01, distance_10, distance_11;
    wire [11:0] path_metrics;
    wire [2:0] pred_metric_0, pred_metric_1;
    wire [1:0] sub_state;
    wire [2:0] acs_metric;
    wire acs_select;
    wire [1:0] best_state;
    wire survivor_we;
    wire survivor_push;
    wire tb_start, tb_en, tb_commit;

    viterbi_control control (
        .clk(clk), .rstn(rstn), .viterbi_enable(viterbi_enable), .input_data(input_data),
        .acs_metric(acs_metric),
        .received_symbol(received_symbol), .path_metrics(path_metrics),
        .pred_metric_0(pred_metric_0), .pred_metric_1(pred_metric_1),
        .sub_state(sub_state), .survivor_we(survivor_we), .survivor_push(survivor_push),
        .tb_start(tb_start), .tb_en(tb_en), .tb_commit(tb_commit),
        .output_done(output_done)
    );

    viterbi_branch_metrics branch_metrics (
        .received_symbol(received_symbol),
        .distance_00(distance_00), .distance_01(distance_01),
        .distance_10(distance_10), .distance_11(distance_11)
    );

    viterbi_acs_unit acs_unit (
        .pred_metric_0(pred_metric_0), .pred_metric_1(pred_metric_1),
        .distance_00(distance_00), .distance_01(distance_01),
        .distance_10(distance_10), .distance_11(distance_11),
        .sub_state(sub_state),
        .survivor_metric(acs_metric), .survivor_select(acs_select)
    );

    viterbi_best_state final_state_selector (
        .path_metrics(path_metrics), .best_state(best_state)
    );

    viterbi_traceback traceback (
        .clk(clk), .rstn(rstn),
        .survivor_we(survivor_we), .survivor_push(survivor_push),
        .survivor_bit(acs_select),
        .tb_start(tb_start), .tb_en(tb_en), .tb_commit(tb_commit),
        .best_state(best_state), .output_data(output_data)
    );
endmodule

`default_nettype wire
