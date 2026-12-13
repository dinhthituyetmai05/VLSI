`timescale 1ns/1ps
module tb_viterbi_env;
    import viterbi_env_pkg::*;
    bit clk=0;
    always #2.5 clk=~clk;
    viterbi_if vif(clk);
    viterbi_scoreboard sb;
    int current_tc=0, plan_tests_passed=0;
    bit test_passed=0;
    viterbi_top dut(.clk(clk),.rstn(vif.rstn),.viterbi_enable(vif.viterbi_enable),
                    .input_data(vif.input_data),.output_data(vif.output_data),.output_done(vif.output_done));
    `include "viterbi_control_checks.svh"

    task automatic pass_tc();
        plan_tests_passed++; $display("[TC%02d] PASS",current_tc);
    endtask
    task automatic idle_cycles(int count,logic [7:0] held);
        repeat(count) begin
            @(posedge clk); #0.1;
            check(vif.output_done===0,"unexpected/stale done while IDLE");
            check(vif.output_data===held,"retain output while IDLE");
            check(dut.control.control_state===0,"remain IDLE");
        end
    endtask
    task automatic apply_reset(bit enable_high=0);
        @(negedge clk); vif.rstn=0; vif.viterbi_enable=enable_high; vif.input_data=16'hffff;
        #0.1; check_reset_state();
        repeat(2) begin @(posedge clk); #0.1; check_reset_state(); end
        @(negedge clk); vif.viterbi_enable=0; vif.rstn=1;
    endtask

    // One accepted frame. Checks reference history before/after every DUT edge.
    // post_wait=0 returns just after N+17, allowing next acceptance at N+18.
    task automatic send_frame(logic [15:0] frame,logic [7:0] expected,
                              int busy_cycle=-1,bit change_bus=0,int post_wait=1);
        logic [7:0] old_output;
        old_output=vif.output_data;
        @(negedge clk); vif.input_data=frame; vif.viterbi_enable=1;
        @(posedge clk); #0.1; check_frame_initialization(frame,old_output);
        for(int cycle=1;cycle<=17;cycle++) begin
            @(negedge clk);
            vif.viterbi_enable=(busy_cycle==cycle);
            if(change_bus) case(cycle%3)
                0: vif.input_data=16'h0000;
                1: vif.input_data=16'hffff;
                2: vif.input_data=16'he2f8;
            endcase
            #0.1;
            if(cycle<=8) check_decode_before(cycle-1,frame);
            if(cycle>=10) check_traceback_before(17-cycle);
            @(posedge clk); #0.1;
            if(cycle<=8) check_decode_after(cycle-1,frame);
            if(cycle==9) check_final_state(frame);
            if(cycle>=10) check_traceback_after(17-cycle);
            check(vif.output_done===(cycle==17),"done must occur only at N+17");
            if(cycle<17) check(vif.output_data===old_output,"hold previous result while busy");
            else begin
                check(vif.output_data===expected,"decoded byte differs from explicit expected");
                sb.check_frame(frame,vif.output_data);
            end
        end
        if(post_wait>0) begin
            @(negedge clk); vif.viterbi_enable=0;
            idle_cycles(post_wait,expected);
        end
    endtask

    task automatic test_reset_idle();
        current_tc=12;
        apply_reset(0); idle_cycles(2,0);
        send_frame(16'hd917,8'hec);
        apply_reset(1); idle_cycles(2,0);
        pass_tc();
    endtask
    task automatic test_reset_during_processing();
        int delays[5];
        current_tc=13;
        delays[0]=1; delays[1]=7; delays[2]=8; delays[3]=12; delays[4]=16;
        foreach(delays[k]) begin
            @(negedge clk); vif.input_data=16'hffff; vif.viterbi_enable=1;
            @(posedge clk); #0.1;
            @(negedge clk); vif.viterbi_enable=0;
            repeat(delays[k]) @(posedge clk);
            #0.1;
            if(delays[k]<8) check(dut.control.control_state===1,"reset target DECODE");
            else if(delays[k]==8) check(dut.control.control_state===2,"reset target SELECT");
            else check(dut.control.control_state===3,"reset target TRACEBACK");
            apply_reset(); idle_cycles(20,0);
            send_frame(viterbi_reference_model::encode(8'h96),8'h96);
        end
        pass_tc();
    endtask
    task automatic test_frame_acceptance();
        current_tc=14;
        apply_reset();
        for(int i=0;i<3;i++) begin
            @(negedge clk); vif.input_data=16'h1234<<i;
            @(posedge clk); #0.1; check_reset_state();
        end
        send_frame(16'hd917,8'hec); send_frame(16'he2f8,8'ha5);
        pass_tc();
    endtask
    task automatic test_input_latching();
        current_tc=15;
        send_frame(16'hd917,8'hec);
        send_frame(16'hd917,8'hec,-1,1);
        pass_tc();
    endtask
    task automatic test_ignore_busy_enable();
        current_tc=16;
        for(int cycle=1;cycle<=17;cycle++)
            send_frame(16'hd917,8'hec,cycle,1,20);
        pass_tc();
    endtask
    task automatic test_held_enable();
        logic [7:0] old_output,wanted;
        current_tc=17; old_output=vif.output_data;
        @(negedge clk); vif.input_data=16'hd917; vif.viterbi_enable=1;
        @(posedge clk); #0.1; check_frame_initialization(16'hd917,old_output);
        for(int cycle=1;cycle<=36;cycle++) begin
            @(negedge clk); vif.input_data=16'he2f8; vif.viterbi_enable=(cycle<=18);
            @(posedge clk); #0.1;
            wanted=(cycle<17)?old_output:((cycle<35)?8'hec:8'ha5);
            check(vif.output_done===((cycle==17)||(cycle==35)),"held-enable done schedule");
            check(vif.output_data===wanted,"held-enable data schedule");
            if(cycle==17) sb.check_frame(16'hd917,vif.output_data);
            if(cycle==18) check_frame_initialization(16'he2f8,8'hec);
            if(cycle==35) sb.check_frame(16'he2f8,vif.output_data);
        end
        pass_tc();
    endtask
    task automatic test_decode_steps();
        current_tc=18; send_frame(16'he2f8,8'ha5); pass_tc();
    endtask
    task automatic test_final_state_selection();
        current_tc=19;
        send_frame(16'h4027,viterbi_reference_model::decode(16'h4027)); pass_tc();
    endtask
    task automatic test_traceback_steps();
        logic [7:0] messages[4];
        current_tc=20;
        messages[0]=0; messages[1]=255; messages[2]=8'ha5; messages[3]=8'hec;
        foreach(messages[i]) send_frame(viterbi_reference_model::encode(messages[i]),messages[i]);
        pass_tc();
    endtask
    task automatic test_completion_timing();
        logic [7:0] messages[4];
        current_tc=21;
        messages[0]=8'h80; messages[1]=8'ha5; messages[2]=8'hec; messages[3]=8'h01;
        foreach(messages[i]) send_frame(viterbi_reference_model::encode(messages[i]),messages[i]);
        pass_tc();
    endtask
    task automatic test_output_retention();
        current_tc=22;
        send_frame(16'hd917,8'hec,-1,0,5); send_frame(16'he2f8,8'ha5,-1,0,5);
        apply_reset(); idle_cycles(5,0); pass_tc();
    endtask
    task automatic test_known_vectors();
        current_tc=23; apply_reset();
        send_frame(16'hd917,8'hec); send_frame(16'he2f8,8'ha5); pass_tc();
    endtask
    task automatic test_all_clean_messages();
        current_tc=24;
        for(int message=0;message<256;message++)
            send_frame(viterbi_reference_model::encode(message[7:0]),message[7:0]);
        pass_tc();
    endtask
    initial begin
        sb=new(); vif.rstn=1; vif.input_data=0; vif.viterbi_enable=0;
        test_reset_idle(); test_reset_during_processing(); test_frame_acceptance();
        test_input_latching(); test_ignore_busy_enable(); test_held_enable();
        test_decode_steps(); test_final_state_selection(); test_traceback_steps();
        test_completion_timing(); test_output_retention(); test_known_vectors();
        test_all_clean_messages(); sb.report();
        check(plan_tests_passed==13,"all top-level vplan items completed");
        $display("TOP PASS: %0d vplan items, %0d completed frames",plan_tests_passed,sb.checked_frames);
        test_passed=1; $finish;
    end
    initial begin #1000000; $fatal(1,"Watchdog expired"); end
endmodule
