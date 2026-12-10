`timescale 1ns/1ps
// Self-checking pipelined testbench for 4-stage wallace_mult (signed, width N).
// Change N to 8/16/32/64/128. Reference uses '*', DUT does not.
module tb_wallace_mult;
    parameter int N = 32;

    logic             clk = 0, rst_n = 0, valid_in = 0;
    logic [N-1:0]     a = '0, b = '0;
    wire              valid_out;
    wire  [2*N-1:0]   product;

    wallace_mult #(.N(N)) dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .valid_in  (valid_in),
        .a         (a),
        .b         (b),
        .valid_out (valid_out),
        .product   (product)
    );

    always #5 clk = ~clk;   // 100 MHz

    function automatic logic [2*N-1:0] expected(
        input logic [N-1:0] x, input logic [N-1:0] y);
        logic signed [2*N-1:0] sx, sy;
        for (int k = 0; k < 2*N; k++) begin
            sx[k] = (k < N) ? x[k] : x[N-1];
            sy[k] = (k < N) ? y[k] : y[N-1];
        end
        return sx * sy;
    endfunction

    logic [N-1:0]   a_q   [$];
    logic [N-1:0]   b_q   [$];
    logic [2*N-1:0] exp_q [$];
    int errors = 0, checked = 0;

    always @(posedge clk) begin
        if (rst_n && valid_out) begin
            logic [N-1:0]          xa, xb;
            logic [2*N-1:0]        e;
            logic signed [N-1:0]   sa, sb;
            logic signed [2*N-1:0] sp;
            xa = a_q.pop_front();
            xb = b_q.pop_front();
            e  = exp_q.pop_front();
            sa = xa; sb = xb; sp = product;
            checked++;
            if (checked <= 30 || product !== e)
                $display("[%0d] %0d-bit signed a=%0d b=%0d -> product=%0d (0x%0h)  %s",
                         checked, N, sa, sb, sp, product,
                         (product === e) ? "OK" : "MISMATCH");
            if (product !== e) begin
                errors++;
                $display("   FAIL expected=0x%0h", e);
            end
        end
    end

    task automatic drive(input logic [N-1:0] x, input logic [N-1:0] y);
        @(posedge clk); #1;
        a = x; b = y; valid_in = 1'b1;
        a_q.push_back(x);
        b_q.push_back(y);
        exp_q.push_back(expected(x, y));
    endtask

    function automatic logic [N-1:0] rnd();
        for (int k = 0; k < N; k++) rnd[k] = $urandom_range(0, 1);
    endfunction

    initial begin
        logic [N-1:0] mn, mx, m1, one;
        logic [N-1:0] corners [8];

        repeat (3) @(posedge clk);
        #1 rst_n = 1'b1;

        mn  = '0; mn[N-1] = 1'b1;
        mx  = ~mn;
        m1  = '1;
        one = 1;
        corners = '{'0, one, m1, mn, mx, mn | one, mx - 1, m1 >> 1};

        foreach (corners[i]) foreach (corners[j])
            drive(corners[i], corners[j]);

        for (int r = 0; r < 500; r++)
            drive(rnd(), rnd());

        @(posedge clk); #1;
        valid_in = 1'b0;
        repeat (8) @(posedge clk);

        if (errors == 0 && exp_q.size() == 0 && checked > 0)
            $display("PASS: %0d pipelined results checked (N=%0d, 4-stage).", checked, N);
        else
            $display("FAILED: errors=%0d checked=%0d pending=%0d", errors, checked, exp_q.size());
        $finish;
    end
endmodule
