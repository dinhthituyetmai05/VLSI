// Included INSIDE tb_viterbi_env. Observe control and traceback read-only.
// Folded architecture timeline from the accepting edge N:
//   N: t=0 resolved; N+1..N+28: t=1..7 x sub_state 0..3; N+29: SELECT;
//   N+30..N+35: traceback t=7..2; N+35: output commit and output_done.
// Survivors live in a stack: survivor_stack[0] = newest row (the one read).
logic [11:0] reference_metrics;      // metrics before the symbol being decoded
trellis_expected_t reference_next;   // expected result of the current symbol
logic [3:0] reference_history[0:7];  // survivors per symbol, bit index = state
logic [1:0] reference_trace_state;
logic [7:0] reference_decoded;
logic [4:0] reference_work;
localparam logic [11:0] INITIAL_METRICS = {3'd7,3'd7,3'd7,3'd0};

task automatic check(bit condition,string description);
    if(!condition) $fatal(1,"[VPLAN %s] %s at %0t",current_id,description,$time);
endtask
function automatic int decode_symbol_of(int cycle); return (cycle-1)/4+1; endfunction
function automatic int decode_sub_of(int cycle);    return (cycle-1)%4;   endfunction
function automatic logic [2:0] step_of_symbol(int t); return (t==1) ? 3'd7 : 3'(t-2); endfunction

task automatic check_traceback_inactive(string where);
    check(dut.tb_start===0 && dut.tb_en===0 && dut.tb_commit===0,{where,": traceback inactive"});
endtask
task automatic check_reset_state();
    check(dut.control.control_state===0,"reset: IDLE");
    check(vif.output_data===0 && vif.output_done===0,"reset: output zero");
    check(dut.control.step_idx===0 && dut.control.sub_state===0,"reset: shared counters");
    check(dut.traceback.traceback_state===0,"reset: traceback state");
    check(dut.survivor_we===0,"reset: no survivor write");
    check_traceback_inactive("reset");
endtask
task automatic check_frame_initialization(logic [15:0] frame,logic [7:0] old_output);
    trellis_expected_t first;
    first=expected_step(INITIAL_METRICS,frame[15:14]);
    // Every legal predecessor at t=0 has older bit 0: nothing needs storing.
    check(first.survivors===4'b0000,"t=0 survivors are all zero");
    reference_history[0]=first.survivors;
    reference_metrics=first.metrics; reference_decoded=0; reference_work=0;
    check(dut.control.control_state===1,"accept: enter DECODE");
    check(dut.control.input_buf===frame[11:0],"accept: static buffer captures input_data[11:0]");
    check(dut.control.sym_reg===frame[13:12],"accept: symbol register holds t=1");
    check(dut.control.path_metrics===reference_metrics,"accept: symbol t=0 resolved at acceptance");
    check(dut.control.step_idx===3'd7 && dut.control.sub_state===0,"accept: step_idx=7, sub_state=0");
    check_traceback_inactive("accept");
    check(vif.output_data===old_output && vif.output_done===0,"accept: retain output");
endtask
task automatic check_decode_before(int cycle,logic [15:0] frame);
    int t,k,destination,a;
    logic [1:0] symbol;
    t=decode_symbol_of(cycle); k=decode_sub_of(cycle);
    destination=schedule_destination(k); a=destination&1;
    symbol=frame>>(14-2*t);
    check(dut.control.control_state===1,"DECODE state");
    check(dut.control.step_idx===step_of_symbol(t),"shared step_idx: 7 then 0..5");
    check(dut.control.sub_state===k[1:0],"sub_state 0..3");
    check(dut.received_symbol===symbol,"MSB-first symbol from static buffer");
    check(dut.survivor_we===(t>=2),"survivor write control (t=1 not stored)");
    check(dut.survivor_push===(t>=3 && k==0),"push the finished row at the first sub_state of t=3..7");
    check_traceback_inactive("DECODE");
    if(k==0) begin
        check(dut.control.path_metrics===reference_metrics,"previous symbol metrics committed");
        reference_next=expected_step(reference_metrics,symbol);
        if(t==1) check(reference_next.survivors===4'b0000,"t=1 survivors are all zero");
    end
    // The in-place schedule must still read the OLD predecessor metrics.
    check(dut.pred_metric_0===reference_metrics[3*(2*a)+:3] &&
          dut.pred_metric_1===reference_metrics[3*(2*a+1)+:3],"predecessor pair for destination");
    check(dut.acs_metric===reference_next.metrics[3*destination+:3],"folded ACS metric");
    check(dut.acs_select===reference_next.survivors[destination],"folded ACS survivor decision");
endtask
task automatic check_decode_after(int cycle,logic [15:0] frame);
    int t,k,step;
    logic [11:0] partial;
    t=decode_symbol_of(cycle); k=decode_sub_of(cycle); step=step_of_symbol(t);
    partial=reference_metrics;
    if(k>=1) partial[2:0]=reference_next.metrics[2:0];
    if(k>=2) partial[5:3]=reference_next.metrics[5:3];
    if(k>=3) partial=reference_next.metrics;
    check(dut.control.path_metrics===partial,"in-place metric update order 00,10,01,11");
    if(k==0) check(dut.control.tmp_pm===reference_next.metrics[2:0],"tmp_pm holds new PM00");
    if(k==1) check(dut.control.tmp_pm===reference_next.metrics[8:6],"tmp_pm holds new PM10");
    if(t>=2) check(dut.traceback.survivor_stack[0][3]===
                   reference_next.survivors[schedule_destination(k)],"survivor bit shifted into row 0");
    // The push on the first sub_state moved the finished rows one level down.
    if(t>=3 && k==0) for(int d=1;d<=t-2;d++)
        check(dut.traceback.survivor_stack[d]===survivor_row_layout(reference_history[t-d]),
              "pushed survivor rows");
    if(k==3) begin
        reference_metrics=reference_next.metrics;
        reference_history[t]=reference_next.survivors;
        if(t>=2) check(dut.traceback.survivor_stack[0]===survivor_row_layout(reference_next.survivors),
                       "complete survivor row in row 0");
    end
    if(cycle==DECODE_CYCLES) begin
        check(dut.control.control_state===2,"seventh symbol enters SELECT");
        check(dut.tb_start===1 && dut.survivor_we===0 && dut.tb_en===0,"SELECT: start traceback after final write");
        check(dut.control.step_idx===3'd5,"SELECT keeps step_idx at 5");
        for(int d=0;d<6;d++)
            check(dut.traceback.survivor_stack[d]===survivor_row_layout(reference_history[7-d]),
                  "complete survivor stack: row d holds t=7-d");
    end else check(dut.control.control_state===1,"remain in DECODE");
endtask
task automatic check_final_state(logic [15:0] frame);
    reference_trace_state=expected_best(reference_metrics);
    check(dut.control.control_state===3,"N+29 enters WAIT_TRACEBACK");
    check(dut.tb_start===0 && dut.tb_en===1,"traceback started once");
    check(dut.traceback.traceback_state===reference_trace_state,"N+29 selects final metrics");
    check(dut.control.step_idx===3'd5,"traceback starts at row 5 (t=7)");
    if(frame==16'h4027) check(dut.traceback.traceback_state===2'b01,"4027 final state 01");
endtask
task automatic check_traceback_before(int index);
    bit decision;
    int t;
    t=index+2;
    check(dut.control.step_idx===index[2:0],"shared step_idx counts 5 down to 0");
    check(dut.traceback.survivor_stack[0]===survivor_row_layout(reference_history[t]),
          "traceback reads the newest stack row (t=index+2)");
    check(dut.survivor_push===0,"no push during traceback");
    check(dut.traceback.traceback_state===reference_trace_state,"traceback current state");
    check(dut.control.control_state===3 && dut.survivor_we===0,"wait without survivor writes");
    check(dut.tb_en===1 && dut.tb_commit===(index==0),"commit only before the last traceback edge");
    decision=reference_history[t][reference_trace_state];
    check(dut.traceback.predecessor_older_bit===decision,"read correct survivor bit");
    reference_decoded[7-t]=reference_trace_state[1];
    if(index>0) begin
        reference_work={reference_trace_state[1],reference_work[4:1]};
        reference_trace_state={reference_trace_state[0],decision};
    end else begin
        // Row 0 is t=2: state {u2,u1}, survivor u0; t=1/t=0 survivors are 0.
        reference_decoded[6]=reference_trace_state[0];
        reference_decoded[7]=decision;
    end
endtask
task automatic check_traceback_after(int index);
    if(index>0) begin
        // Pop p=6-index stored decoded bits in bit 0 of the freed rows:
        // the m-th newest bit (m=0..p-1) is in row 5-m (= reference_work[4-m]).
        for(int m=0;m<6-index;m++)
            check(dut.traceback.survivor_stack[5-m][0]===reference_work[4-m],"decoded bits in freed stack rows");
        if(index>1)
            check(dut.traceback.survivor_stack[0]===survivor_row_layout(reference_history[index+1]),
                  "pop brings the next older row to row 0");
        check(dut.traceback.traceback_state===reference_trace_state,"recover predecessor state");
        check(dut.control.control_state===3 && dut.control.step_idx===3'(index-1),"traceback continues");
    end else begin
        check(vif.output_data===reference_decoded,"three final bits included in output");
        check(dut.tb_en===0 && dut.tb_commit===0,"traceback stops after final edge");
        check(dut.control.control_state===0,"controller ready immediately after completion");
    end
endtask
