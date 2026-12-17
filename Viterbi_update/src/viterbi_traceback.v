`timescale 1ns/1ps
`default_nettype none

// Survivor stack (t=2..7) and six-step traceback for the folded K=3 decoder.
//
// The decoder writes rows in time order t=2..7 and the traceback reads them in
// reverse order t=7..2, so the survivor memory is a LIFO of six 4-bit rows:
// survivor_stack[0] is always the newest row and the only row ever read.
//
//   DECODE  : survivor_we shifts each survivor bit into the row-0 MSB,
//             row0 <= {bit, row0[3:1]} (destinations 00, 10, 01, 11 at
//             sub_state 0..3). After four cycles row0[k] is the survivor of
//             destination {k[0], k[1]}, so state s reads row0[{s[0], s[1]}].
//             survivor_push (sub_state 0 of t=3..7) moves rows 0..4 down to
//             1..5 on the same edge that starts the next row in row 0.
//             After t=7: row0 = t7, row1 = t6, ..., row5 = t2.
//   TRACEBACK: every step except the commit pops the stack (row i <= row i+1)
//             and stores the decoded bit in bit 0 of the freed row 5. After
//             the five pops row0 = t2 and bit 0 of rows 1..5 = u7..u3, so no
//             separate decoded-bit register is needed.
//
// The survivors of t=0 and t=1 are always 0 (every legal predecessor then has
// older bit 0), so they are not stored. At the commit step (row 0 = t2) the
// state is {u2, u1} and the survivor read is u0: three bits commit at once.
module viterbi_traceback (
    input  wire clk,
    input  wire rstn,
    input  wire survivor_we,
    input  wire survivor_push,
    input  wire survivor_bit,
    input  wire tb_start,
    input  wire tb_en,
    input  wire tb_commit,
    input  wire [1:0] best_state,
    output reg  [7:0] output_data
);
    reg [3:0] survivor_stack [0:5];   // no reset: fully rewritten every frame
    reg [1:0] traceback_state;

    wire [3:0] newest_row = survivor_stack[0];
    wire predecessor_older_bit = newest_row[{traceback_state[0], traceback_state[1]}];
    wire tb_shift = tb_en && !tb_commit;   // pop

    // Row 0: survivor bits during DECODE, row 1 on a pop.
    always @(posedge clk) begin
        if (survivor_we)
            survivor_stack[0] <= {survivor_bit, survivor_stack[0][3:1]};
        else if (tb_shift)
            survivor_stack[0] <= survivor_stack[1];
    end

    // Rows 1..4 share one enable (push or pop): a single clock-gating bank.
    always @(posedge clk) begin
        if (survivor_push) begin
            survivor_stack[1] <= survivor_stack[0];
            survivor_stack[2] <= survivor_stack[1];
            survivor_stack[3] <= survivor_stack[2];
            survivor_stack[4] <= survivor_stack[3];
        end else if (tb_shift) begin
            survivor_stack[1] <= survivor_stack[2];
            survivor_stack[2] <= survivor_stack[3];
            survivor_stack[3] <= survivor_stack[4];
            survivor_stack[4] <= survivor_stack[5];
        end
    end

    // Row 5: pushed row 4, or (pop) the decoded bit in bit 0. Bits 3:1 are
    // never read after a pop, so they simply follow row 4 (no mux).
    always @(posedge clk) begin
        if (survivor_push || tb_shift)
            survivor_stack[5] <= {survivor_stack[4][3:1],
                                  survivor_push ? survivor_stack[4][0] : traceback_state[1]};
    end

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            traceback_state <= 2'd0;
        end else if (tb_start) begin
            traceback_state <= best_state;
        end else if (tb_shift) begin
            traceback_state <= {traceback_state[0], predecessor_older_bit};
        end
    end

    // output_data[7] is the first information bit u0; bits 4..0 = u3..u7.
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            output_data <= 8'd0;
        end else if (tb_commit) begin
            output_data <= {predecessor_older_bit, traceback_state[0], traceback_state[1],
                            survivor_stack[5][0], survivor_stack[4][0], survivor_stack[3][0],
                            survivor_stack[2][0], survivor_stack[1][0]};
        end
    end
endmodule

`default_nettype wire
