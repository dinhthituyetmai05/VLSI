`timescale 1ns/1ps
`default_nettype none

// Hard-decision Hamming distances between the received symbol and the four
// possible codewords. Boolean form (no adders) sharing x = s[1] ^ s[0]:
//   distance = 2 only when both bits differ, 1 when exactly one bit differs.
module viterbi_branch_metrics (
    input  wire [1:0] received_symbol,
    output wire [1:0] distance_00,
    output wire [1:0] distance_01,
    output wire [1:0] distance_10,
    output wire [1:0] distance_11
);
    wire s1 = received_symbol[1];
    wire s0 = received_symbol[0];
    wire x  = s1 ^ s0;

    assign distance_00 = { s1 &  s0,  x};
    assign distance_11 = {~s1 & ~s0,  x};
    assign distance_01 = { s1 & ~s0, ~x};
    assign distance_10 = {~s1 &  s0, ~x};
endmodule

`default_nettype wire
