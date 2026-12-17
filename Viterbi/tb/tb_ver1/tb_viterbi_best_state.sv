`timescale 1ns/1ps
module tb_viterbi_best_state;
    import viterbi_env_pkg::*;
    logic [11:0] path_metrics;
    wire [1:0] best_state;
    bit test_passed=0;
    int cases_run=0;
    viterbi_best_state dut(.*);
    task automatic run_case(logic [11:0] metrics);
        logic [1:0] expected;
        path_metrics=metrics; expected=expected_best(metrics); #1;
        if(best_state!==expected)
            $fatal(1,"VPLAN 4.3.1 selector metrics=%03h expected=%b actual=%b",metrics,expected,best_state);
        cases_run++;
    endtask
    task automatic test_best_state();
        logic [11:0] metrics;
        for(int winner=0;winner<4;winner++) begin
            metrics={3'd6,3'd4,3'd3,3'd1};
            metrics[0+:3]=metrics[3*winner+:3]; metrics[3*winner+:3]=1;
            run_case(metrics);
            metrics={4{3'd7}}; metrics[3*winner+:3]=0; run_case(metrics);
            metrics={4{3'd5}}; metrics[3*winner+:3]=4; run_case(metrics);
        end
        for(int a=0;a<4;a++) for(int b=a+1;b<4;b++) begin
            metrics={4{3'd5}}; metrics[3*a+:3]=2; metrics[3*b+:3]=2; run_case(metrics);
        end
        run_case({3'd5,3'd2,3'd2,3'd4});
        for(int excluded=0;excluded<4;excluded++) begin
            metrics={4{3'd2}}; metrics[3*excluded+:3]=5; run_case(metrics);
        end
        run_case({4{3'd0}}); run_case({4{3'd5}}); run_case({4{3'd7}});
        // Every nonempty subset of tied minima, at low/middle/high metrics.
        for(int mask=1;mask<16;mask++) for(int level=0;level<3;level++) begin
            metrics={4{3'd7}};
            for(int s=0;s<4;s++) if(mask & (1<<s)) metrics[3*s+:3]=3'(level*3);
            run_case(metrics);
        end
        // Exhaustive: all 4,096 packed 3-bit metric vectors.
        for(int value=0;value<4096;value++) run_case(value[11:0]);
        // End on zero so every input bit toggles in both directions.
        run_case(12'h000);
        $display("VPLAN 4.3.1 PASS: test_best_state; unique minima, every tied subset, all-infinity and all 4096 vectors (%0d cases)",cases_run);
    endtask
    initial begin test_best_state(); test_passed=1; #1; $finish; end
endmodule
