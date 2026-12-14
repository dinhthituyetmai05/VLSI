`timescale 1ns/1ps
module tb_viterbi_traceback;
    bit clk=0;
    always #2.5 clk=~clk;
    logic rstn=1, survivor_we=0, tb_start=0;
    logic [2:0] survivor_addr=0;
    logic [3:0] survivor_select=0;
    logic [1:0] best_state=0;
    wire tb_done;
    wire [7:0] output_data;
    bit test_passed=0;
    int operations=0;
    logic [3:0] history[0:7];
    viterbi_traceback dut(.*);

    task automatic reset_unit();
        @(negedge clk); #0.6; rstn=0;
        #0.2;
        if(dut.tb_busy!==0 || tb_done!==0 || output_data!==0 ||
            dut.traceback_index!==0 || dut.traceback_state!==0 || dut.decoded_work!==0)
            $fatal(1,"Traceback async reset failed");
        @(negedge clk); rstn=1; survivor_we=0; tb_start=0;
    endtask
    task automatic write_history(int pattern);
        for(int index=0;index<8;index++) begin
            history[index]=4'((index*5+pattern*3) ^ (pattern%2?15:0));
            @(negedge clk); survivor_we=1; survivor_addr=index[2:0]; survivor_select=history[index];
            @(posedge clk); #0.2;
            if(dut.survivor_memory[index]!==history[index]) $fatal(1,"Survivor write failed index=%0d",index);
        end
        // Attempt writes to every address with write enable LOW.
        for(int index=0;index<8;index++) begin
            @(negedge clk); survivor_we=0; survivor_addr=index[2:0]; survivor_select=~history[index];
            @(posedge clk); #0.2;
            for(int j=0;j<8;j++) if(dut.survivor_memory[j]!==history[j])
                $fatal(1,"Disabled survivor write changed entry %0d",j);
        end
    endtask
    task automatic run_operation(int initial_state,int pattern);
        int state, previous;
        logic [7:0] recovered, held;
        held=output_data; state=initial_state; recovered=0;
        write_history(pattern);
        @(negedge clk); best_state=initial_state[1:0]; tb_start=1;
        @(posedge clk); #0.2;
        if(dut.tb_busy!==1 || dut.traceback_index!==7 || dut.traceback_state!==initial_state[1:0] ||
            dut.decoded_work!==0 || tb_done!==0 || output_data!==held)
            $fatal(1,"Traceback start capture failed");
        for(int index=7;index>=0;index--) begin
            @(negedge clk); tb_start=0; best_state=~initial_state[1:0];
            survivor_select=~history[index]; #0.2;
            if(dut.traceback_index!==index[2:0] || dut.traceback_state!==state[1:0] ||
                dut.tb_busy!==1 || tb_done!==(index==0))
                $fatal(1,"Traceback step/lookahead mismatch index=%0d",index);
            // Arithmetic predecessor enumeration, independent of RTL concat.
            recovered[7-index]=(state>=2);
            previous=(state%2)*2+int'(history[index][state]);
            @(posedge clk); #0.2;
            if(dut.traceback_state!==previous[1:0] || dut.decoded_work!==recovered)
                $fatal(1,"Recovered predecessor/bit mismatch");
            if(index>0) begin
                if(output_data!==held || dut.traceback_index!==3'(index-1) || dut.tb_busy!==1)
                    $fatal(1,"Early commit or incorrect decrement");
            end else if(output_data!==recovered || dut.tb_busy!==0 || tb_done!==0 || dut.traceback_index!==0)
                $fatal(1,"Final bit missing or traceback did not stop");
            state=previous;
        end
        repeat(3) begin
            @(posedge clk); #0.2;
            if(output_data!==recovered || dut.tb_busy!==0 || tb_done!==0 || dut.traceback_index!==0)
                $fatal(1,"Extra traversal, underflow or stale output");
        end
        operations++;
    endtask
    task automatic test_traceback_operation();
        reset_unit();
        for(int state=0;state<4;state++) run_operation(state,state);
        $display("VPLAN 5.1.1 PASS: test_traceback_operation; distinct RAM entries, write gating, capture, 8 steps and all states");
    endtask
    task automatic test_traceback_output();
        for(int pattern=4;pattern<8;pattern++) for(int state=0;state<4;state++)
            run_operation(state,pattern);
        // Abort a standalone operation at its final active step, then recover.
        write_history(9);
        @(negedge clk); best_state=3; tb_start=1;
        @(posedge clk); #0.2;
        @(negedge clk); tb_start=0;
        repeat(7) @(posedge clk);
        #0.2;
        if(tb_done!==1 || dut.traceback_index!==0) $fatal(1,"Abort setup is not final step");
        reset_unit(); run_operation(2,10);
        $display("VPLAN 5.1.2 PASS: test_traceback_output; lookahead, bit order, final bit, retention, consecutive patterns and abort/recovery; operations=%0d",operations);
    endtask
    initial begin
        test_traceback_operation(); test_traceback_output();
        test_passed=1; #1; $finish;
    end
    initial begin #100000; $fatal(1,"Traceback watchdog expired"); end
endmodule
