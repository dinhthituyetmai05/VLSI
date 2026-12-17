`timescale 1ns/1ps
module tb_viterbi_env;
    import viterbi_env_pkg::*;
    bit clk=0;
    always #2.5 clk=~clk;
    viterbi_if vif(clk);
    viterbi_scoreboard sb;
    string current_id="startup", current_task;
    int plan_tests_passed=0, seed, seed_work, unused;
    int single_cases=0, double_cases=0, single_recovered=0, double_recovered=0, ambiguous_cases=0;
    bit full_double=0, exhaustive=0, test_passed=0;
    viterbi_top dut(.clk(clk),.rstn(vif.rstn),.viterbi_enable(vif.viterbi_enable),
        .input_data(vif.input_data),.output_data(vif.output_data),.output_done(vif.output_done));
    `include "viterbi_control_checks.svh"
    `include "viterbi_top_monitor.svh"

    task automatic begin_test(string id,string name);
        current_id=id; current_task=name; $display("VPLAN %s START: %s",id,name);
    endtask
    task automatic pass_test();
        plan_tests_passed++; $display("VPLAN %s PASS: %s",current_id,current_task);
    endtask
    task automatic idle_cycles(int count,logic [7:0] held);
        repeat(count) begin
            @(posedge clk); #0.2;
            check(vif.output_done===0,"unexpected/stale done while IDLE");
            check(vif.output_data===held,"retain output while IDLE");
            check(dut.control.control_state===0,"remain IDLE");
        end
    endtask
    task automatic apply_reset(bit enable_high=0);
        // Assert between rising AND falling edges; check before next posedge.
        @(negedge clk); #0.6; vif.rstn=0; vif.viterbi_enable=enable_high; vif.input_data=16'hffff;
        #0.2; check_reset_state();
        repeat(2) begin @(posedge clk); #0.2; check_reset_state(); end
        @(negedge clk); vif.viterbi_enable=0; vif.rstn=1;
    endtask

    // post_wait=0 permits acceptance at N+36. The monitor independently
    // checks actual acceptance, latency, golden results and frame accounting.
    task automatic send_frame(logic [15:0] frame,logic [7:0] expected,
        int busy_cycle=-1,bit change_bus=0,int post_wait=1,bit hold_enable=0);
        logic [7:0] old_output;
        old_output=vif.output_data;
        @(negedge clk); vif.input_data=frame; vif.viterbi_enable=1;
        @(posedge clk); #0.2; check_frame_initialization(frame,old_output);
        for(int cycle=1;cycle<=DECODE_LATENCY;cycle++) begin
            @(negedge clk);
            vif.viterbi_enable=hold_enable || busy_cycle==cycle || (busy_cycle==0 && cycle%2==1);
            if(change_bus) vif.input_data=frame ^ (16'h5a5a+cycle*16'h1111);
            #0.2;
            if(cycle<=DECODE_CYCLES) check_decode_before(cycle,frame);
            if(cycle==SELECT_CYCLE) check(dut.control.control_state===2 && dut.tb_start===1,"SELECT before N+29");
            if(cycle>SELECT_CYCLE) check_traceback_before(DECODE_LATENCY-cycle);
            @(posedge clk); #0.2;
            if(cycle<=DECODE_CYCLES) check_decode_after(cycle,frame);
            if(cycle==SELECT_CYCLE) check_final_state(frame);
            if(cycle>SELECT_CYCLE) check_traceback_after(DECODE_LATENCY-cycle);
            check(vif.output_done===(cycle==DECODE_LATENCY),"done only at N+35");
            if(cycle<DECODE_LATENCY) check(vif.output_data===old_output,"retain previous output while busy");
            else check(vif.output_data===expected,"explicit expected output");
        end
        if(post_wait>0) begin
            @(negedge clk); vif.viterbi_enable=0; idle_cycles(post_wait,expected);
        end
    endtask
    task automatic send_clean(logic [7:0] message,int gap=1,bit held=0);
        send_frame(viterbi_reference_model::encode(message),message,-1,0,gap,held);
    endtask
    task automatic held_burst(int count);
        logic [7:0] message;
        for(int n=0;n<count;n++) begin message=8'h81+n*8'h17; send_clean(message,0,1); end
        @(negedge clk); vif.viterbi_enable=0; idle_cycles(2,message);
    endtask

    task automatic test_initial_reset();
        begin_test("1.1.1","test_initial_reset");
        #1; vif.rstn=0; #0.2; check_reset_state();
        repeat(2) begin @(posedge clk); #0.2; check_reset_state(); end
        @(negedge clk); vif.rstn=1; idle_cycles(2,0);
        apply_reset(0); send_clean(8'hec);
        apply_reset(1); idle_cycles(3,0); pass_test();
    endtask
    task automatic test_midframe_reset();
        begin_test("1.1.2","test_midframe_reset");
        // After N+phase: phase 0..27 = DECODE (every step_idx x sub_state),
        // 28 = SELECT, 29..34 = WAIT_TRACEBACK rows 5..0, 35 = output_done.
        for(int phase=0;phase<=DECODE_LATENCY;phase++) begin
            @(negedge clk); vif.input_data=16'hffff ^ (phase*16'h1123); vif.viterbi_enable=1;
            @(posedge clk); #0.2;
            for(int step=0;step<phase;step++) begin
                @(negedge clk); vif.viterbi_enable=0; @(posedge clk); #0.2;
            end
            if(phase<DECODE_CYCLES) begin
                check(dut.control.control_state===1,"reset target DECODE");
                check(dut.control.step_idx===step_of_symbol(phase/4+1),"reset every DECODE step_idx");
                check(dut.control.sub_state===2'(phase%4),"reset every sub_state");
            end else if(phase==DECODE_CYCLES) check(dut.control.control_state===2,"reset target SELECT");
            else if(phase<DECODE_LATENCY) begin
                check(dut.control.control_state===3,"reset target WAIT_TRACEBACK");
                check(dut.control.step_idx===3'(DECODE_LATENCY-1-phase),"reset every traceback row");
            end else check(vif.output_done===1,"reset during output_done");
            apply_reset(phase%2); idle_cycles(20,0); send_clean(8'h96 ^ phase[7:0]);
        end
        check(sb.aborted_frames==DECODE_LATENCY,"35 in-flight frames aborted"); pass_test();
    endtask
    task automatic test_enable_control();
        begin_test("1.2.1","test_enable_control");
        apply_reset(); send_clean(8'h00); send_clean(8'ha5); idle_cycles(FRAME_INTERVAL,8'ha5);
        held_burst(4); pass_test();
    endtask
    task automatic test_frame_arrival();
        logic [15:0] frame;
        begin_test("2.1.1","test_frame_arrival"); held_burst(5);
        for(int gap=1;gap<=20;gap++) begin
            frame=16'h4027 ^ (gap*16'h1317);
            send_frame(frame,viterbi_reference_model::decode(frame),-1,0,gap);
        end
        send_clean(8'h19,64); send_clean(8'h98,128); held_burst(3); pass_test();
    endtask
    task automatic test_input_latching();
        begin_test("2.1.2","test_input_latching");
        // Enable pulses at every busy cycle N+1..N+35 while the bus changes.
        for(int cycle=1;cycle<=DECODE_LATENCY;cycle++) send_frame(16'hd917,8'hec,cycle,1,20);
        send_frame(16'he2f8,8'ha5,0,1,20); send_clean(8'h19); pass_test();
    endtask
    task automatic test_output_timing();
        begin_test("2.2.1","test_output_timing");
        send_clean(8'h80); send_clean(8'h01); send_clean(8'ha5); send_clean(8'hec);
        held_burst(4); pass_test();
    endtask
    task automatic test_output_integrity();
        begin_test("2.2.2","test_output_integrity");
        send_frame(16'hd917,8'hec,-1,0,5); send_frame(16'he2f8,8'ha5,-1,0,5);
        send_frame(16'h035f,8'h19,-1,0,5); send_frame(16'hef5c,8'h98,-1,0,5);
        send_frame(16'h4027,viterbi_reference_model::decode(16'h4027));
        sb.report(); apply_reset(); idle_cycles(5,0); pass_test();
    endtask
    task automatic test_noise_free();
        begin_test("6.1.1","test_noise_free");
        for(int message=0;message<256;message++) send_clean(message[7:0],message%3);
        pass_test();
    endtask
    task automatic check_injected(logic [7:0] message,logic [15:0] mask,bit double_error);
        logic [15:0] received;
        logic [7:0] golden;
        received=viterbi_reference_model::encode(message)^mask;
        golden=viterbi_reference_model::decode(received);
        if(double_error) begin double_cases++; if(golden==message) double_recovered++; end
        else begin single_cases++; if(golden==message) single_recovered++; end
        if(viterbi_reference_model::tie_count(received)>1) ambiguous_cases++;
        send_frame(received,golden,-1,0,0);
    endtask
    task automatic test_error_injection();
        begin_test("6.1.2","test_error_injection");
        for(int message=0;message<256;message++) begin
            for(int p=0;p<16;p++) check_injected(message[7:0],16'h1<<p,0);
            if(full_double) begin
                for(int a=0;a<16;a++) for(int b=a+1;b<16;b++)
                    check_injected(message[7:0],(16'h1<<a)|(16'h1<<b),1);
            end else begin
                // Eight distinct pairs span every coded-bit position.
                for(int p=0;p<8;p++) check_injected(message[7:0],(16'h1<<p)|(16'h1<<(15-p)),1);
            end
        end
        check(single_cases==4096 && double_cases==(full_double?30720:2048),"error-injection counts");
        $display("FEC observations: single recovered=%0d/%0d double recovered=%0d/%0d ambiguous=%0d; recovery is not a pass criterion",
            single_recovered,single_cases,double_recovered,double_cases,ambiguous_cases);
        send_clean(8'h96); pass_test();
    endtask
    task automatic test_golden_stress();
        logic [15:0] frame;
        begin_test("6.2.1","test_golden_stress");
        for(int n=0;n<4;n++) begin
            case(n) 0:frame=0; 1:frame=16'hffff; 2:frame=16'haaaa; 3:frame=16'h5555; endcase
            send_frame(frame,viterbi_reference_model::decode(frame));
        end
        for(int n=0;n<512;n++) begin
            frame=16'($urandom());
            send_frame(frame,viterbi_reference_model::decode(frame),-1,0,$urandom_range(20,0));
            if(n%64==63) send_clean(8'h81 ^ n[7:0]);
        end
        if(exhaustive) for(int n=0;n<65536;n++)
            send_frame(n[15:0],viterbi_reference_model::decode(n[15:0]),-1,0,0);
        send_clean(8'h19); pass_test();
    endtask

    initial begin
        sb=new(); vif.rstn=1; vif.input_data=0; vif.viterbi_enable=0;
        if(!$value$plusargs("SEED=%d",seed)) seed=12345;
        void'($value$plusargs("FULL_DOUBLE=%b",full_double));
        void'($value$plusargs("EXHAUSTIVE=%b",exhaustive));
        seed_work=seed; unused=$urandom(seed_work);
        $display("TOP SEED=%0d FULL_DOUBLE=%b EXHAUSTIVE=%b latency=%0d",seed,full_double,exhaustive,DECODE_LATENCY);
        test_initial_reset(); test_midframe_reset(); test_enable_control();
        test_frame_arrival(); test_input_latching(); test_output_timing();
        test_output_integrity(); test_noise_free(); test_error_injection(); test_golden_stress();
        sb.report(); check(plan_tests_passed==10,"ten top-level vplan items completed");
        $display("TOP PASS: %0d vplan items, %0d completed frames",plan_tests_passed,sb.checked_frames);
        test_passed=1; #1; $finish;
    end
    initial begin #100000000; $fatal(1,"Watchdog expired"); end
endmodule
