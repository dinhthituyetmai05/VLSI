`timescale 1ns/1ps
module tb_viterbi_branch_metrics;
    import viterbi_env_pkg::*;
    logic [1:0] received_symbol;
    wire [1:0] distance_00,distance_01,distance_10,distance_11;
    bit test_passed=0;
    viterbi_branch_metrics dut(.*);
    task automatic test_bmu();
        for(int symbol=0;symbol<4;symbol++) begin
            received_symbol=symbol; #1;
            if(distance_00!==2'(hamming2(received_symbol,0)) ||
               distance_01!==2'(hamming2(received_symbol,1)) ||
               distance_10!==2'(hamming2(received_symbol,2)) ||
               distance_11!==2'(hamming2(received_symbol,3)))
                $fatal(1,"VPLAN 3.1.1 distance mismatch symbol=%b",received_symbol);
        end
        for(int symbol=0;symbol<4;symbol++) begin
            received_symbol=symbol; #1;
            if(int'(distance_00)+int'(distance_11)!=2 ||
               int'(distance_01)+int'(distance_10)!=2)
                $fatal(1,"VPLAN 3.1.1 symmetry mismatch symbol=%b",received_symbol);
        end
        $display("VPLAN 3.1.1 PASS: test_bmu; 16 expected distances and symmetry");
    endtask
    initial begin test_bmu(); test_passed=1; #1; $finish; end
endmodule
