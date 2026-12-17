`timescale 1ns/1ps
// Folded ACS unit: one destination per sub_state (00, 10, 01, 11).
// Expected values come from the independent trellis enumeration in the package.
module tb_viterbi_acs_unit;
    import viterbi_env_pkg::*;
    logic [2:0] pred_metric_0, pred_metric_1;
    logic [1:0] distance_00,distance_01,distance_10,distance_11;
    logic [1:0] sub_state;
    wire [2:0] survivor_metric;
    wire survivor_select;
    bit test_passed=0;
    int seed,seed_work,unused,cases_run=0;
    int wins[4][3]; // path 0 strict, path 1 strict, tie for every destination
    viterbi_acs_unit dut(.*);
    function automatic logic [1:0] encoded_branch(int u,int a,int b);
        logic [1:0] symbol;
        symbol[1]=u^a^b; symbol[0]=u^b; return symbol;
    endfunction
    // metrics: full packed {PM11,PM10,PM01,PM00}; the unit sees only the
    // predecessor pair selected for the destination visited at sub_state k.
    task automatic run_case(logic [11:0] metrics,logic [1:0] symbol,int k);
        trellis_expected_t expected;
        int destination,a;
        destination=schedule_destination(k); a=destination&1;
        expected=expected_step(metrics,symbol);
        sub_state=k[1:0];
        pred_metric_0=metrics[3*(2*a)+:3]; pred_metric_1=metrics[3*(2*a+1)+:3];
        distance_00=hamming2(symbol,0); distance_01=hamming2(symbol,1);
        distance_10=hamming2(symbol,2); distance_11=hamming2(symbol,3); #1;
        if(survivor_metric!==expected.metrics[3*destination+:3] ||
           survivor_select!==expected.survivors[destination])
            $fatal(1,"VPLAN 4.2.1 ACS unit metrics=%03h symbol=%b sub_state=%0d expected=%0d/%b actual=%0d/%b",
                   metrics,symbol,k,expected.metrics[3*destination+:3],expected.survivors[destination],
                   survivor_metric,survivor_select);
        cases_run++;
    endtask
    task automatic test_acs_unit();
        logic [11:0] metrics, next;
        logic [1:0] symbols[3];
        logic [11:0] sequence_expected[3];
        int a,u,destination,pred0,pred1,b0,b1;
        if(!$value$plusargs("SEED=%d",seed)) seed=12345;
        seed_work=seed; unused=$urandom(seed_work);
        $display("ACS UNIT SEED=%0d",seed);
        foreach(wins[d,o]) wins[d][o]=0;
        // Exhaustive: every sub_state, symbol and predecessor-metric pair.
        for(int k=0;k<4;k++) for(int symbol=0;symbol<4;symbol++)
        for(int p0=0;p0<=METRIC_INF;p0++) for(int p1=0;p1<=METRIC_INF;p1++) begin
            destination=schedule_destination(k); a=destination&1;
            metrics=12'($urandom());
            metrics[3*(2*a)+:3]=p0; metrics[3*(2*a+1)+:3]=p1;
            run_case(metrics,symbol[1:0],k);
        end
        if(cases_run!=1024) $fatal(1,"VPLAN 4.2.1 exhaustive sweep incomplete");
        // Directed strict-win/strict-loss/tie outcomes for every destination.
        for(int k=0;k<4;k++) begin
            destination=schedule_destination(k);
            a=destination&1; u=(destination>>1)&1; pred0=2*a; pred1=pred0+1;
            for(int symbol=0;symbol<4;symbol++) for(int outcome=0;outcome<3;outcome++) begin
                b0=hamming2(symbol[1:0],encoded_branch(u,a,0));
                b1=hamming2(symbol[1:0],encoded_branch(u,a,1));
                metrics={4{3'd7}};
                metrics[3*pred0+:3]=4-b0-(outcome==0);
                metrics[3*pred1+:3]=4-b1-(outcome==1);
                run_case(metrics,symbol[1:0],k);
                if(survivor_select !== (outcome==1))
                    $fatal(1,"VPLAN 4.2.1 wrong destination survivor winner");
                wins[destination][outcome]++;
            end
        end
        foreach(wins[d,o]) if(wins[d][o]==0) $fatal(1,"VPLAN 4.2.1 missing directed outcome");
        // Documented sequence 11, 10, 00 from state 00, stepped through the
        // folded schedule one destination at a time.
        symbols[0]=3; symbols[1]=2; symbols[2]=0;
        sequence_expected[0]={3'd7,3'd0,3'd7,3'd2};
        sequence_expected[1]={3'd2,3'd3,3'd0,3'd3};
        sequence_expected[2]={3'd3,3'd0,3'd3,3'd2};
        metrics={3'd7,3'd7,3'd7,3'd0};
        for(int i=0;i<3;i++) begin
            next=metrics;
            for(int k=0;k<4;k++) begin
                run_case(metrics,symbols[i],k);
                next[3*schedule_destination(k)+:3]=survivor_metric;
            end
            if(next!==sequence_expected[i]) $fatal(1,"VPLAN 4.2.1 documented sequence mismatch");
            metrics=next;
        end
        // Saturation: infinity on both inputs stays infinity, ties pick path 0.
        for(int k=0;k<4;k++) for(int symbol=0;symbol<4;symbol++) begin
            run_case({4{3'd7}},symbol[1:0],k);
            if(survivor_metric!==3'd7 || survivor_select!==0) $fatal(1,"VPLAN 4.2.1 saturation");
        end
        $display("VPLAN 4.2.1 PASS: test_acs_unit; %0d cases: all 4 destinations x 4 symbols x 64 metric pairs, win/loss/tie, sequence and saturation",
                 cases_run);
    endtask
    initial begin test_acs_unit(); test_passed=1; #1; $finish; end
endmodule
