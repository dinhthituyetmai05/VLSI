`timescale 1ns/1ps
// Standalone survivor stack (row 0 = newest, after six rows: row d = t=7-d)
// and six-step traceback; decoded bits are stored in the freed rows.
// Expected bits come from the original eight-step arithmetic traceback with
// the t=0/t=1 survivors fixed at zero, independent of the RTL shortcuts.
module tb_viterbi_traceback;
    import viterbi_env_pkg::*;
    bit clk=0;
    always #2.5 clk=~clk;
    logic rstn=1, survivor_we=0, survivor_push=0, survivor_bit=0, tb_start=0, tb_en=0, tb_commit=0;
    logic [1:0] best_state=0;
    wire [7:0] output_data;
    bit test_passed=0;
    int operations=0;
    logic [3:0] history[0:7];   // history[t][state] = predecessor older bit
    viterbi_traceback dut(.*);

    task automatic reset_unit();
        @(negedge clk); #0.6; rstn=0;
        #0.2;
        if(output_data!==0 || dut.traceback_state!==0)
            $fatal(1,"Traceback async reset failed");
        @(negedge clk); rstn=1; survivor_we=0; survivor_push=0; tb_start=0; tb_en=0; tb_commit=0;
    endtask
    task automatic write_history(int pattern);
        history[0]=0; history[1]=0;
        for(int row=0;row<6;row++) begin
            history[row+2]=4'((row*5+pattern*3) ^ (pattern%2?15:0));
            // Four sub_state cycles per row, destinations 00, 10, 01, 11.
            // The first sub_state of every row after the first pushes the
            // finished row down while the new bit enters row 0.
            for(int k=0;k<4;k++) begin
                @(negedge clk); survivor_we=1; survivor_push=(k==0 && row>0);
                survivor_bit=history[row+2][schedule_destination(k)];
                @(posedge clk); #0.2;
                if(dut.survivor_stack[0][3]!==survivor_bit)
                    $fatal(1,"Survivor bit not shifted into row 0, row=%0d k=%0d",row,k);
                if(k==0) for(int d=1;d<=row;d++)
                    if(dut.survivor_stack[d]!==survivor_row_layout(history[row+2-d]))
                        $fatal(1,"Push failed: stack[%0d] row=%0d",d,row);
            end
            if(dut.survivor_stack[0]!==survivor_row_layout(history[row+2]))
                $fatal(1,"Survivor row write failed row=%0d",row);
        end
        // Hold: no write, no push and no pop (control guarantees tb_commit implies tb_en).
        for(int i=0;i<10;i++) begin
            @(negedge clk); survivor_we=0; survivor_push=0; tb_en=0; tb_commit=0;
            survivor_bit=~survivor_bit;
            @(posedge clk); #0.2;
            for(int d=0;d<6;d++) if(dut.survivor_stack[d]!==survivor_row_layout(history[7-d]))
                $fatal(1,"Idle cycle changed stack row %0d",d);
        end
        @(negedge clk); survivor_we=0;
    endtask
    task automatic run_operation(int initial_state,int pattern);
        int state, previous;
        logic [7:0] recovered, held;
        logic [4:0] work;
        bit decision;
        held=output_data;
        write_history(pattern);
        // Reference: original eight-step traceback over t=7..0.
        recovered=0; state=initial_state;
        for(int t=7;t>=0;t--) begin
            recovered[7-t]=(state>=2);
            state=(state%2)*2+int'(history[t][state]);
        end
        state=initial_state; work=0;
        @(negedge clk); best_state=initial_state[1:0]; tb_start=1;
        @(posedge clk); #0.2;
        if(dut.traceback_state!==initial_state[1:0] || output_data!==held)
            $fatal(1,"Traceback start capture failed");
        for(int index=5;index>=0;index--) begin
            @(negedge clk); tb_start=0; best_state=~initial_state[1:0];
            tb_en=1; tb_commit=(index==0);
            survivor_we=0; survivor_push=0; survivor_bit=~survivor_bit; #0.2;
            if(dut.survivor_stack[0]!==survivor_row_layout(history[index+2]))
                $fatal(1,"Newest stack row is not t=%0d at index=%0d",index+2,index);
            decision=history[index+2][state];
            if(dut.traceback_state!==state[1:0] || dut.predecessor_older_bit!==decision)
                $fatal(1,"Traceback state/survivor read mismatch index=%0d",index);
            // Arithmetic predecessor enumeration, independent of RTL concat.
            previous=(state%2)*2+int'(decision);
            if(index>0) work={1'(state>=2),work[4:1]};
            @(posedge clk); #0.2;
            if(index>0) begin
                if(dut.traceback_state!==previous[1:0])
                    $fatal(1,"Recovered predecessor mismatch index=%0d",index);
                // After 6-index pops the m-th newest decoded bit sits in row 5-m.
                for(int m=0;m<6-index;m++) if(dut.survivor_stack[5-m][0]!==work[4-m])
                    $fatal(1,"Decoded bit %0d not in freed row %0d at index=%0d",m,5-m,index);
                if(output_data!==held) $fatal(1,"Early commit index=%0d",index);
            end else if(output_data!==recovered)
                $fatal(1,"Final three bits missing: expected=%b actual=%b",recovered,output_data);
            state=previous;
        end
        if(work!==recovered[4:0]) $fatal(1,"Reference shift register disagrees with arithmetic traceback");
        @(negedge clk); tb_en=0; tb_commit=0;
        held=dut.traceback_state;
        repeat(3) begin
            @(posedge clk); #0.2;
            if(output_data!==recovered || dut.traceback_state!==held)
                $fatal(1,"Extra traversal or stale output");
        end
        operations++;
    endtask
    task automatic test_traceback_operation();
        reset_unit();
        for(int state=0;state<4;state++) run_operation(state,state);
        $display("VPLAN 5.1.1 PASS: test_traceback_operation; 6 rows x 4 shifted bits, push/hold, capture, 6 steps and all states");
    endtask
    task automatic test_traceback_output();
        for(int pattern=4;pattern<8;pattern++) for(int state=0;state<4;state++)
            run_operation(state,pattern);
        // Abort a standalone operation at its final (commit) step, then recover.
        write_history(9);
        @(negedge clk); best_state=3; tb_start=1;
        @(posedge clk); #0.2;
        for(int index=5;index>0;index--) begin
            @(negedge clk); tb_start=0; tb_en=1; tb_commit=0;
            @(posedge clk);
        end
        @(negedge clk); tb_commit=1; #0.2;
        if(tb_commit!==1) $fatal(1,"Abort setup is not final step");
        reset_unit();
        if(output_data!==0) $fatal(1,"Aborted traceback committed output");
        run_operation(2,10);
        $display("VPLAN 5.1.2 PASS: test_traceback_output; bit order, three final bits, retention, consecutive patterns and abort/recovery; operations=%0d",operations);
    endtask
    initial begin
        test_traceback_operation(); test_traceback_output();
        test_passed=1; #1; $finish;
    end
    initial begin #200000; $fatal(1,"Traceback watchdog expired"); end
endmodule
