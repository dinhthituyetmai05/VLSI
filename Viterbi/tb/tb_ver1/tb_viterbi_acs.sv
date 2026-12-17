`timescale 1ns/1ps
module tb_viterbi_acs;
    import viterbi_env_pkg::*;
    logic [2:0] predecessor_metric_0, predecessor_metric_1;
    logic [1:0] branch_metric_0, branch_metric_1;
    wire [2:0] survivor_metric;
    wire survivor_select;
    bit test_passed=0;
    int cases_run=0, strict0=0, strict1=0, ties=0, saturation_ties=0, saturated=0;
    viterbi_acs #(.METRIC_WIDTH(METRIC_WIDTH)) dut(.*);
    task automatic test_acs();
        acs_expected_t expected;
        int c0,c1;
        for(int p0=0;p0<=METRIC_INF;p0++) for(int p1=0;p1<=METRIC_INF;p1++)
        for(int b0=0;b0<3;b0++) for(int b1=0;b1<3;b1++) begin
            expected=expected_acs(p0,p1,b0,b1);
            predecessor_metric_0=p0; predecessor_metric_1=p1;
            branch_metric_0=b0; branch_metric_1=b1; #1;
            if(survivor_metric!==expected.metric || survivor_select!==expected.select_path)
                $fatal(1,"VPLAN 4.1.1 ACS (%0d+%0d,%0d+%0d) expected=%0d/%b actual=%0d/%b",
                    p0,b0,p1,b1,expected.metric,expected.select_path,survivor_metric,survivor_select);
            c0=(p0+b0>METRIC_INF)?METRIC_INF:p0+b0; c1=(p1+b1>METRIC_INF)?METRIC_INF:p1+b1;
            if(c0<c1) strict0++; else if(c1<c0) strict1++; else ties++;
            if(p0+b0>METRIC_INF || p1+b1>METRIC_INF) saturated++;
            if(c0==METRIC_INF && c1==METRIC_INF && p0+b0!=p1+b1) saturation_ties++;
            cases_run++;
        end
        if(cases_run!=576 || strict0==0 || strict1==0 || ties==0 || saturated==0 || saturation_ties==0)
            $fatal(1,"ACS enumeration incomplete");
        // The nested sweep ends with p0=7. Return to zero as a checked legal
        // vector so its MSB has BOTH toggle directions, not just 0 -> 1.
        predecessor_metric_0=0; predecessor_metric_1=0;
        branch_metric_0=0; branch_metric_1=0; #1;
        if(survivor_metric!==0 || survivor_select!==0) $fatal(1,"ACS return-to-zero failed");
        $display("VPLAN 4.1.1 PASS: test_acs; %0d legal 3-bit combinations; strict0=%0d strict1=%0d ties=%0d saturated=%0d saturation-induced ties=%0d",
            cases_run,strict0,strict1,ties,saturated,saturation_ties);
    endtask
    initial begin test_acs(); test_passed=1; #1; $finish; end
endmodule
