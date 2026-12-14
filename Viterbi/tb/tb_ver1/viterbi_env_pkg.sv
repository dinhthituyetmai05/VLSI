package viterbi_env_pkg;
    localparam int DECODE_LATENCY = 17;
    localparam int FRAME_INTERVAL = 18;
    typedef struct packed {
        logic [4:0] metric;
        logic select_path;
    } acs_expected_t;
    typedef struct packed {
        logic [19:0] metrics;
        logic [3:0] survivors;
    } trellis_expected_t;

    function automatic int hamming2(logic [1:0] a, logic [1:0] b);
        return int'(a[0]^b[0])+int'(a[1]^b[1]);
    endfunction
    function automatic acs_expected_t expected_acs(int p0,int p1,int b0,int b1);
        acs_expected_t result;
        int c0,c1;
        c0=p0+b0; if(c0>31) c0=31;
        c1=p1+b1; if(c1>31) c1=31;
        result.select_path=(c1<c0);
        result.metric=result.select_path ? c1 : c0;
        return result;
    endfunction
    // Enumerate encoder transitions independently of the RTL's four ACS instances.
    function automatic trellis_expected_t expected_step(logic [19:0] current,logic [1:0] symbol);
        trellis_expected_t result;
        int best[4];
        int a,b,destination,candidate;
        logic [1:0] codeword;
        result.survivors=0;
        for(int s=0;s<4;s++) best[s]=31;
        for(int predecessor=0;predecessor<4;predecessor++) begin
            a=(predecessor>>1)&1; b=predecessor&1;
            for(int u=0;u<2;u++) begin
                destination=(u<<1)|a;
                codeword={1'b0,1'b0};
                codeword[1]=u^a^b; codeword[0]=u^b;
                candidate=int'(current[5*predecessor+:5])+hamming2(symbol,codeword);
                if(candidate>31) candidate=31;
                if(candidate<best[destination] ||
                   (candidate==best[destination] && b==0)) begin
                    best[destination]=candidate;
                    result.survivors[destination]=b;
                end
            end
        end
        for(int s=0;s<4;s++) result.metrics[5*s+:5]=best[s];
        return result;
    endfunction
    function automatic logic [1:0] expected_best(logic [19:0] metrics);
        int minimum;
        logic [1:0] state;
        minimum=32; state=0;
        for(int s=0;s<4;s++) if(int'(metrics[5*s+:5])<minimum) begin
            minimum=int'(metrics[5*s+:5]); state=s;
        end
        return state;
    endfunction

    typedef enum {TX_FRAME, TX_RESET} tx_kind_t;

    class viterbi_item;
        tx_kind_t kind;
        logic [15:0] frame;
        logic [7:0] message;
        logic [15:0] error_mask;
        int unsigned reset_after_cycles;
        int unsigned idle_gap;

        function new(tx_kind_t kind = TX_FRAME);
            this.kind = kind;
            frame = '0;
            message = '0;
            error_mask = '0;
            reset_after_cycles = 0;
            idle_gap = 0;
        endfunction
    endclass

    class viterbi_reference_model;
        static bit codebook_ready = 0;
        static logic [15:0] codebook[256];
        static int tie_keys[256];
        // Encoder convention matches the fixed MSB-first top-level interface.
        static function logic [15:0] encode(logic [7:0] message);
            logic newest, older;
            logic [15:0] encoded;
            newest = 0;
            older = 0;
            for (int i = 0; i < 8; i++) begin
                logic u;
                u = message[7-i];
                encoded[15-2*i] = u ^ newest ^ older;
                encoded[14-2*i] = u ^ older;
                older = newest;
                newest = u;
            end
            return encoded;
        endfunction

        static function int unsigned reverse8(logic [7:0] value);
            int unsigned reversed;
            reversed = 0;
            for (int i = 0; i < 8; i++) reversed = (reversed << 1) | value[i];
            return reversed;
        endfunction

        // Maximum-likelihood hard-decision decoder. On equal Hamming distance,
        // choose the candidate with the smallest reverse8(message), matching RTL ties.
        static function logic [7:0] decode(logic [15:0] received);
            int best_distance;
            int best_tie_key;
            logic [7:0] best_message;
            best_distance = 17;
            best_tie_key = 256;
            best_message = 0;
            if (!codebook_ready) begin
                for (int m = 0; m < 256; m++) begin
                    codebook[m] = encode(m[7:0]);
                    tie_keys[m] = reverse8(m[7:0]);
                end
                codebook_ready = 1;
            end
            for (int m = 0; m < 256; m++) begin
                logic [15:0] codeword;
                int distance;
                int tie_key;
                codeword = codebook[m];
                distance = $countones(received ^ codeword);
                tie_key = tie_keys[m];
                if ((distance < best_distance) ||
                    ((distance == best_distance) && (tie_key < best_tie_key))) begin
                    best_distance = distance;
                    best_tie_key = tie_key;
                    best_message = m[7:0];
                end
            end
            return best_message;
        endfunction

        static function int tie_count(logic [15:0] received);
            logic [7:0] ignored;
            int minimum, count, distance;
            ignored = decode(received); // Initialize the independent codebook.
            minimum = 17; count = 0;
            for (int m = 0; m < 256; m++) begin
                distance = $countones(received ^ codebook[m]);
                if (distance < minimum) begin minimum = distance; count = 1; end
                else if (distance == minimum) count++;
            end
            return count;
        endfunction
    endclass

    class viterbi_scoreboard;
        typedef struct packed {
            logic [15:0] frame;
            logic [7:0] expected;
            int accepted_cycle;
        } pending_frame_t;
        pending_frame_t pending[$];
        int unsigned accepted_frames;
        int unsigned aborted_frames;
        int unsigned checked_frames;
        int unsigned errors;
        logic [7:0] held_output;

        function new();
            checked_frames = 0;
            errors = 0;
            accepted_frames = 0;
            aborted_frames = 0;
            held_output = 0;
        endfunction

        function void accept_frame(logic [15:0] frame, int cycle);
            pending_frame_t item;
            if (pending.size() != 0) $fatal(1, "Overlapping frame acceptance at cycle %0d", cycle);
            if ($isunknown(frame)) $fatal(1, "Unknown accepted input");
            item.frame = frame;
            item.expected = viterbi_reference_model::decode(frame);
            item.accepted_cycle = cycle;
            pending.push_back(item);
            accepted_frames++;
        endfunction

        function void abort_pending();
            aborted_frames += pending.size();
            pending.delete();
            held_output = 0;
        endfunction

        function void observe_output(int cycle, logic done, logic [7:0] actual);
            pending_frame_t item;
            bit due;
            if ($isunknown({done, actual})) $fatal(1, "Unknown output at cycle %0d", cycle);
            due = 0;
            if (pending.size() != 0) begin
                item = pending[0];
                due = (cycle == item.accepted_cycle + DECODE_LATENCY);
                if (cycle > item.accepted_cycle + DECODE_LATENCY)
                    $fatal(1, "Timeout waiting for accepted frame %h", item.frame);
            end
            if (done !== due)
                $fatal(1, "Missing, early, duplicate or unexpected done: cycle=%0d due=%b done=%b", cycle, due, done);
            if (done) begin
                item = pending.pop_front();
                if (actual !== item.expected)
                    $fatal(1, "Golden mismatch: rx=%h expected=%h actual=%h", item.frame, item.expected, actual);
                checked_frames++;
                held_output = actual;
            end else if (actual !== held_output)
                $fatal(1, "Output changed outside commit: held=%h actual=%h", held_output, actual);
        endfunction

        function void report();
            if (errors != 0) $fatal(1, "Scoreboard found %0d error(s)", errors);
            if (pending.size() != 0 || accepted_frames != checked_frames + aborted_frames)
                $fatal(1, "Frame accounting failed: accepted=%0d completed=%0d aborted=%0d pending=%0d",
                    accepted_frames, checked_frames, aborted_frames, pending.size());
            $display("SCOREBOARD PASS: accepted=%0d completed=%0d aborted=%0d pending=0",
                accepted_frames, checked_frames, aborted_frames);
        endfunction
    endclass

endpackage
