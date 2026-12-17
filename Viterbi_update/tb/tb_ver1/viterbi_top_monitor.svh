// Acceptance-driven observer. It does not call the driver's send_frame task.
int monitor_cycle = 0;
realtime last_rising_edge = -1;

always @(posedge clk or negedge vif.rstn) begin
    if (vif.rstn === 0) begin
        if (sb != null) sb.abort_pending();
    end else if (vif.rstn === 1) begin
        last_rising_edge = $realtime;
        monitor_cycle++;
        // Sample the pre-edge FSM; the DUT accepts only IDLE && enable.
        if (dut.control.control_state === 0 && vif.viterbi_enable === 1)
            sb.accept_frame(vif.input_data, monitor_cycle);
        #0.1;
        sb.observe_output(monitor_cycle, vif.output_done, vif.output_data);
    end
end

// Reset is the only permitted asynchronous output change. During a valid
// cycle (and while holding a result), data/done may change only at a clock edge.
always @(vif.output_data or vif.output_done) begin
    if (vif.rstn === 1 && last_rising_edge >= 0 && $realtime != last_rising_edge)
        $fatal(1, "Top output changed between rising edges at %0t", $time);
end

always @(negedge clk) begin
    if (vif.rstn === 1 && sb != null && last_rising_edge >= 0) begin
        if ($isunknown({vif.output_data, vif.output_done}) || vif.output_data !== sb.held_output)
            $fatal(1, "Output is not known/stable across the valid/hold cycle");
    end
end
