`timescale 1ns/1ps
module tb_viterbi_best_state;
    import viterbi_env_pkg::*;
    logic [19:0] path_metrics;
    wire [1:0] best_state;
    bit test_passed=0;
    int cases_run=0;
    viterbi_best_state dut(.*);
    task automatic run_case(logic [19:0] metrics);
        logic [1:0] expected;
        path_metrics=metrics; expected=expected_best(metrics); #1;
        if(best_state!==expected)
            $fatal(1,"VPLAN 4.3.1 selector metrics=%05h expected=%b actual=%b",metrics,expected,best_state);
        cases_run++;
    endtask
    task automatic test_best_state();
        logic [19:0] metrics;
        for(int winner=0;winner<4;winner++) begin
            metrics={5'd13,5'd9,5'd5,5'd1};
            metrics[0+:5]=metrics[5*winner+:5]; metrics[5*winner+:5]=1;
            run_case(metrics);
            metrics={4{5'd31}}; metrics[5*winner+:5]=0; run_case(metrics);
            metrics={4{5'd8}}; metrics[5*winner+:5]=7; run_case(metrics);
        end
        for(int a=0;a<4;a++) for(int b=a+1;b<4;b++) begin
            metrics={4{5'd7}}; metrics[5*a+:5]=2; metrics[5*b+:5]=2; run_case(metrics);
        end
        run_case({5'd7,5'd2,5'd2,5'd5});
        for(int excluded=0;excluded<4;excluded++) begin
            metrics={4{5'd2}}; metrics[5*excluded+:5]=7; run_case(metrics);
        end
        run_case({4{5'd0}}); run_case({4{5'd8}}); run_case({4{5'd31}});
        // Every nonempty subset of tied minima, at low/middle/high metrics.
        for(int mask=1;mask<16;mask++) for(int level=0;level<3;level++) begin
            metrics={4{5'd31}};
            for(int s=0;s<4;s++) if(mask & (1<<s)) metrics[5*s+:5]=5'(level*15);
            run_case(metrics);
        end
        $display("VPLAN 4.3.1 PASS: test_best_state; unique minima, every tied subset and all infinity");
    endtask
    initial begin test_best_state(); test_passed=1; #1; $finish; end
endmodule
