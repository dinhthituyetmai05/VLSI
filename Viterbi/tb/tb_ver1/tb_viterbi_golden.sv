`timescale 1ns/1ps
// Separate file-driven test. The output file is the sole source of expected bytes.
module tb_viterbi_golden;
    bit clk=0;
    always #2.5 clk=~clk;
    logic rstn, viterbi_enable;
    logic [15:0] input_data;
    wire [7:0] output_data;
    wire output_done;
    bit test_passed=0;
    int vectors_checked=0;
    int input_file,output_file,input_status,output_status;
    string input_path,output_path,input_word,output_word;
    logic [15:0] received;
    logic [7:0] expected;

    viterbi_top dut(.clk(clk),.rstn(rstn),.viterbi_enable(viterbi_enable),
                    .input_data(input_data),.output_data(output_data),.output_done(output_done));

    function automatic bit valid_binary(string word,int width);
        if(word.len()!=width) return 0;
        for(int i=0;i<word.len();i++)
            if(word[i]!=8'h30 && word[i]!=8'h31) return 0;
        return 1;
    endfunction

    task automatic send_and_check(logic [15:0] frame,logic [7:0] golden,int vector_number);
        logic [7:0] previous_output;
        previous_output=output_data;
        @(negedge clk); input_data=frame; viterbi_enable=1;
        @(posedge clk); #0.1;
        if(output_done!==0 || output_data!==previous_output)
            $fatal(1,"GOLDEN vector=%0d: output changed at acceptance",vector_number);
        for(int cycle=1;cycle<=17;cycle++) begin
            @(negedge clk); viterbi_enable=0;
            @(posedge clk); #0.1;
            if(cycle<17) begin
                if(output_done!==0 || output_data!==previous_output)
                    $fatal(1,"GOLDEN vector=%0d: early done/output change at N+%0d",vector_number,cycle);
            end else begin
                if(output_done!==1)
                    $fatal(1,"GOLDEN vector=%0d: missing done at N+17",vector_number);
                if(output_data!==golden)
                    $fatal(1,"GOLDEN vector=%0d input=%016b expected=%08b actual=%08b",
                           vector_number,frame,golden,output_data);
            end
        end
        @(posedge clk); #0.1;
        if(output_done!==0 || output_data!==golden)
            $fatal(1,"GOLDEN vector=%0d: done pulse/output hold failed at N+18",vector_number);
    endtask

    initial begin
        rstn=0; viterbi_enable=0; input_data=0;
        // These defaults assume simulation is launched from Viterbi/sim.
        if(!$value$plusargs("GOLDEN_INPUT=%s",input_path)) input_path="../tb/golden_inout/input.txt";
        if(!$value$plusargs("GOLDEN_OUTPUT=%s",output_path)) output_path="../tb/golden_inout/output.txt";
        $display("GOLDEN_INPUT=%s",input_path);
        $display("GOLDEN_OUTPUT=%s",output_path);
        input_file=$fopen(input_path,"r"); output_file=$fopen(output_path,"r");
        if(input_file==0 || output_file==0)
            $fatal(1,"Cannot open golden files; check GOLDEN_DIR / GOLDEN_INPUT / GOLDEN_OUTPUT");
        repeat(2) @(negedge clk);
        #0.1;
        if(output_done!==0 || output_data!==0) $fatal(1,"GOLDEN: reset outputs not zero");
        rstn=1;
        forever begin
            input_status=$fscanf(input_file,"%s",input_word);
            output_status=$fscanf(output_file,"%s",output_word);
            if(input_status!=1 || output_status!=1) begin
                if(input_status==1 || output_status==1)
                    $fatal(1,"Golden files have different vector counts at vector %0d",vectors_checked+1);
                if(!$feof(input_file) || !$feof(output_file))
                    $fatal(1,"Golden file read failed before EOF");
                if(vectors_checked==0) $fatal(1,"Golden files contain no vectors");
                break;
            end
            if(!valid_binary(input_word,16) || !valid_binary(output_word,8))
                $fatal(1,"Invalid golden vector=%0d: expected 16/8 binary digits, got <%s>/<%s>",
                       vectors_checked+1,input_word,output_word);
            if($sscanf(input_word,"%b",received)!=1 || $sscanf(output_word,"%b",expected)!=1)
                $fatal(1,"Cannot parse golden vector=%0d",vectors_checked+1);
            send_and_check(received,expected,vectors_checked+1);
            vectors_checked++;
            if(vectors_checked%100==0) $display("GOLDEN progress: %0d vectors checked",vectors_checked);
        end
        $fclose(input_file); $fclose(output_file);
        $display("GOLDEN PASS: %0d file pairs checked; latency=17 cycles; done pulse and output hold checked",vectors_checked);
        // Publish completion before $finish so external observers can see the flag.
        test_passed=1; #1; $finish;
    end
    initial begin #10000000; $fatal(1,"GOLDEN watchdog expired"); end
endmodule
