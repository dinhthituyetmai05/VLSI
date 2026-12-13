`timescale 1ns/1ps

interface viterbi_if(input logic clk);
    logic rstn;
    logic viterbi_enable;
    logic [15:0] input_data;
    logic [7:0] output_data;
    logic output_done;

    // Driver changes inputs on falling edges. Monitor samples after rising-edge NBA updates.
    clocking drv_cb @(negedge clk);
        output rstn, viterbi_enable, input_data;
    endclocking

    clocking mon_cb @(posedge clk);
        input #1step rstn, viterbi_enable, input_data, output_data, output_done;
    endclocking
endinterface
