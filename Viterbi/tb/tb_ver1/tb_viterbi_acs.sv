`timescale 1ns/1ps
module tb_viterbi_acs;
    import viterbi_env_pkg::*;
    logic [4:0] predecessor_metric_0,predecessor_metric_1;
    logic [1:0] branch_metric_0,branch_metric_1;
    wire [4:0] survivor_metric;
    wire survivor_select;
    bit test_passed=0;
    int tc,cases_run=0;
    viterbi_acs dut(.*);
    task automatic run_case(int p0,int p1,int b0,int b1);
        acs_expected_t expected;
        expected=expected_acs(p0,p1,b0,b1);
        predecessor_metric_0=p0; predecessor_metric_1=p1;
        branch_metric_0=b0; branch_metric_1=b1; #1;
        if(survivor_metric!==expected.metric || survivor_select!==expected.select_path)
            $fatal(1,"[TC%02d] ACS (%0d+%0d,%0d+%0d) expected=(%0d,%0d) actual=(%0d,%0d)",
                   tc,p0,b0,p1,b1,expected.metric,expected.select_path,survivor_metric,survivor_select);
        cases_run++;
    endtask
    initial begin
        tc=3;
        run_case(2,5,1,2); run_case(5,2,2,1);
        run_case(4,4,1,2); run_case(4,4,2,1);
        $display("[TC03] PASS: both strict winners");
        tc=4;
        run_case(0,0,0,0); run_case(4,3,1,2); run_case(28,29,2,1);
        $display("[TC04] PASS: finite ties 0,5,30");
        tc=5;
        for(int p=28;p<=31;p++) begin run_case(p,31,2,0); run_case(31,p,0,2); end
        run_case(30,29,2,2); run_case(29,30,2,2);
        run_case(30,28,2,2); run_case(28,30,2,2);
        $display("[TC05] PASS: saturation and post-saturation comparison");
        tc=6;
        for(int b=0;b<3;b++) begin run_case(31,12,b,2); run_case(12,31,2,b); end
        for(int b0=0;b0<3;b0++) for(int b1=0;b1<3;b1++) run_case(31,31,b0,b1);
        $display("[TC06] PASS: infinity, total ACS cases=%0d",cases_run);
        test_passed=1; $finish;
    end
endmodule
