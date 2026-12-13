`timescale 1ns/1ps
module tb_viterbi_acs_unit;
    import viterbi_env_pkg::*;
    logic [19:0] current_metrics;
    logic [1:0] distance_00,distance_01,distance_10,distance_11;
    wire [19:0] next_metrics;
    wire [3:0] survivor_select;
    bit test_passed=0;
    int tc,seed,seed_work,unused;
    int wins[4][3]; // path 0 strict, path 1 strict, tie for every destination
    viterbi_acs_unit dut(.*);
    function automatic logic [1:0] encoded_branch(int u,int a,int b);
        logic [1:0] symbol;
        symbol[1]=u^a^b; symbol[0]=u^b; return symbol;
    endfunction
    task automatic run_case(logic [19:0] metrics,logic [1:0] symbol);
        trellis_expected_t expected;
        expected=expected_step(metrics,symbol);
        current_metrics=metrics;
        distance_00=hamming2(symbol,0); distance_01=hamming2(symbol,1);
        distance_10=hamming2(symbol,2); distance_11=hamming2(symbol,3); #1;
        if(next_metrics!==expected.metrics || survivor_select!==expected.survivors)
            $fatal(1,"[TC%02d] ACS unit metrics=%05h symbol=%b expected=%05h/%b actual=%05h/%b",
                   tc,metrics,symbol,expected.metrics,expected.survivors,next_metrics,survivor_select);
    endtask
    initial begin
        logic [19:0] metrics;
        logic [19:0] sequence_expected[3];
        logic [1:0] symbols[3];
        int a,u,pred0,pred1,b0,b1;
        if(!$value$plusargs("SEED=%d",seed)) seed=12345;
        seed_work=seed; unused=$urandom(seed_work);
        $display("ACS UNIT SEED=%0d",seed);
        foreach(wins[d,o]) wins[d][o]=0;
        tc=7;
        for(int symbol=0;symbol<4;symbol++)
            run_case({5'd15,5'd9,5'd4,5'd1},symbol[1:0]);
        for(int destination=0;destination<4;destination++) begin
            a=destination&1; u=(destination>>1)&1; pred0=2*a; pred1=pred0+1;
            for(int symbol=0;symbol<4;symbol++) for(int outcome=0;outcome<3;outcome++) begin
                b0=hamming2(symbol[1:0],encoded_branch(u,a,0));
                b1=hamming2(symbol[1:0],encoded_branch(u,a,1));
                metrics={4{5'd31}};
                metrics[5*pred0+:5]=10-b0-(outcome==0);
                metrics[5*pred1+:5]=10-b1-(outcome==1);
                run_case(metrics,symbol[1:0]);
                if(survivor_select[destination] !== (outcome==1))
                    $fatal(1,"[TC07] wrong destination survivor winner");
                wins[destination][outcome]++;
            end
        end
        foreach(wins[d,o]) if(wins[d][o]==0) $fatal(1,"[TC07] missing directed outcome");
        $display("[TC07] PASS: packing, all destinations and predecessor outcomes");
        tc=8;
        symbols[0]=3; symbols[1]=2; symbols[2]=0;
        sequence_expected[0]={5'd31,5'd0,5'd31,5'd2};
        sequence_expected[1]={5'd2,5'd3,5'd0,5'd3};
        sequence_expected[2]={5'd3,5'd0,5'd3,5'd2};
        metrics={5'd31,5'd31,5'd31,5'd0};
        for(int i=0;i<3;i++) begin
            run_case(metrics,symbols[i]);
            if(next_metrics!==sequence_expected[i]) $fatal(1,"[TC08] documented sequence mismatch");
            metrics=next_metrics;
        end
        $display("[TC08] PASS: 11 -> 10 -> 00, metrics and survivor decisions");
        tc=9;
        for(int n=0;n<1000;n++) begin
            for(int s=0;s<4;s++) metrics[5*s+:5]=$urandom_range(31,0);
            run_case(metrics,2'($urandom_range(3,0)));
        end
        $display("[TC09] PASS: 1000 constrained random cases, seed=%0d",seed);
        test_passed=1; $finish;
    end
endmodule
