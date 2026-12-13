`timescale 1ns/1ps
module tb_viterbi_branch_metrics;
    import viterbi_env_pkg::*;
    logic [1:0] received_symbol;
    wire [1:0] distance_00,distance_01,distance_10,distance_11;
    bit test_passed=0;
    viterbi_branch_metrics dut(.*);
    initial begin
        for(int symbol=0;symbol<4;symbol++) begin
            received_symbol=symbol; #1;
            if(distance_00!==2'(hamming2(received_symbol,0)) ||
               distance_01!==2'(hamming2(received_symbol,1)) ||
               distance_10!==2'(hamming2(received_symbol,2)) ||
               distance_11!==2'(hamming2(received_symbol,3)))
                $fatal(1,"[TC01] distance mismatch symbol=%b",received_symbol);
        end
        $display("[TC01] PASS: four symbols and four Hamming distances");
        for(int symbol=0;symbol<4;symbol++) begin
            received_symbol=symbol; #1;
            if(int'(distance_00)+int'(distance_11)!=2 ||
               int'(distance_01)+int'(distance_10)!=2)
                $fatal(1,"[TC02] symmetry mismatch symbol=%b",received_symbol);
        end
        $display("[TC02] PASS: distance symmetry");
        test_passed=1; $finish;
    end
endmodule
