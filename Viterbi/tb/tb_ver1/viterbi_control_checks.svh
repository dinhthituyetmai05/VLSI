// Included INSIDE tb_viterbi_env. All accesses below are read-only.
logic [19:0] reference_metrics;
logic [3:0] reference_history[0:7];
logic [1:0] reference_trace_state;
logic [7:0] reference_decoded;

task automatic check(bit condition,string description);
    if(!condition) $fatal(1,"[TC%02d] %s at %0t",current_tc,description,$time);
endtask
task automatic check_reset_state();
    check(dut.control.control_state===0,"reset: IDLE");
    check(vif.output_data===0 && vif.output_done===0,"reset: output zero");
    check(dut.control.path_metrics==={5'd31,5'd31,5'd31,5'd0},"reset: initial metrics");
    check(dut.control.encoded_shift===0 && dut.control.decoded_work===0,"reset: work registers");
endtask
task automatic check_frame_initialization(logic [15:0] frame,logic [7:0] old_output);
    reference_metrics={5'd31,5'd31,5'd31,5'd0}; reference_decoded=0;
    check(dut.control.control_state===1,"accept: enter DECODE");
    check(dut.control.encoded_shift===frame,"accept: capture frame");
    check(dut.control.path_metrics===reference_metrics,"accept: initialize metrics");
    check(dut.control.symbol_index===0 && dut.control.decoded_work===0,"accept: clear index/work");
    check(vif.output_data===old_output && vif.output_done===0,"accept: retain output");
endtask
task automatic check_decode_before(int index,logic [15:0] frame);
    trellis_expected_t expected;
    logic [1:0] symbol;
    symbol=(frame>>(14-2*index));
    check(dut.control.control_state===1,"DECODE state");
    check(dut.control.symbol_index===index[2:0],"DECODE index");
    check(dut.received_symbol===symbol,"MSB-first received symbol");
    check(dut.control.path_metrics===reference_metrics,"DECODE previous metrics");
    expected=expected_step(reference_metrics,symbol);
    check(dut.survivor_select===expected.survivors,"combinational survivor decision");
    reference_metrics=expected.metrics;
    reference_history[index]=expected.survivors;
endtask
task automatic check_decode_after(int index,logic [15:0] frame);
    check(dut.control.path_metrics===reference_metrics,"DECODE updated metrics");
    check(dut.control.survivor_memory[index]===reference_history[index],"survivor write address/data");
    check(dut.control.encoded_shift===(frame<<(2*(index+1))),"encoded shift order");
    if(index==7) begin
        check(dut.control.control_state===2,"eighth update enters SELECT");
        for(int i=0;i<8;i++)
            check(dut.control.survivor_memory[i]===reference_history[i],"complete survivor history");
    end
endtask
task automatic check_final_state(logic [15:0] frame);
    reference_trace_state=expected_best(reference_metrics);
    check(dut.control.control_state===3,"N+9 enters TRACEBACK");
    check(dut.control.traceback_state===reference_trace_state,"N+9 selects final metrics");
    check(dut.control.traceback_index===7,"traceback starts at index 7");
    if(frame==16'h4027) check(dut.control.traceback_state===2'b01,"4027 final state 01");
endtask
task automatic check_traceback_before(int index);
    bit decision;
    check(dut.control.traceback_index===index[2:0],"traceback index 7 down to 0");
    check(dut.control.traceback_state===reference_trace_state,"traceback current state");
    decision=reference_history[index][reference_trace_state];
    check(dut.control.predecessor_older_bit===decision,"read correct survivor bit");
    reference_decoded[7-index]=reference_trace_state[1];
    reference_trace_state={reference_trace_state[0],decision};
endtask
task automatic check_traceback_after(int index);
    check(dut.control.decoded_work===reference_decoded,"recover information bit");
    check(dut.control.traceback_state===reference_trace_state,"recover predecessor state");
    if(index==0) check(vif.output_data===reference_decoded,"last bit included in output");
endtask
