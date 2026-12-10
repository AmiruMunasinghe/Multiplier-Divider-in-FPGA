`timescale 1ns/1ps
// Self-checking testbench for goldschmidt_divider (signed, compile-time width N).
// Change N to 8/16/32/64/128. The divider is approximate (Mitchell multipliers,
// ~99% accuracy per the paper), so each result is checked against the exact
// quotient with a tolerance of
//   |dut - exact| <= REL_TOL*|exact| + ABS_LSB * 2^-EXT
module tb_goldschmidt_divider;
    parameter int N   = 32;
    parameter int EXT = 32;
    localparam real REL_TOL = 0.012;    // 1.2 %  (model worst case ~0.9 %)
    localparam real ABS_LSB = 8.0;      // few LSBs for truncation of tiny quotients

    logic             clk = 0, rst_n = 0, start = 0;
    logic [N-1:0]     dividend = '0, divisor = '0;
    wire              busy, done, error;
    wire [N+EXT-1:0]  quotient;

    goldschmidt_divider #(.N(N), .EXT(EXT)) dut (
        .clk(clk), .rst_n(rst_n), .start(start),
        .dividend(dividend), .divisor(divisor),
        .busy(busy), .done(done), .error(error), .quotient(quotient)
    );

    always #5 clk = ~clk;

    function automatic logic [N-1:0] rnd();
        for (int k = 0; k < N; k++) rnd[k] = $urandom_range(0, 1);
    endfunction

    int  errors = 0, checked = 0;
    real max_rel = 0.0;

    task automatic run(input logic [N-1:0] a, input logic [N-1:0] b);
        int   cycles;
        logic signed [N-1:0]     sa, sb;
        logic signed [N+EXT-1:0] sq;
        real  ex, got, lo, hi, tol, err, rel;
        bit   ok;

        @(posedge clk); #1;
        dividend = a; divisor = b; start = 1;
        @(posedge clk); #1;
        start = 0;

        cycles = 0;
        while (!done && cycles < 100) begin @(posedge clk); #1; cycles++; end
        checked++;

        sa = a; sb = b;
        if (sb == 0) begin
            ok = (cycles < 100) && error && (quotient == '0);
            $display("[%0d] %0d-bit a=%0d b=0 -> DIV BY ZERO error=%b quotient=%0d  %s",
                     checked, N, sa, error, quotient, ok ? "OK" : "MISMATCH");
        end else begin
            sq  = quotient;
            got = $itor(sq) / (2.0 ** EXT);
            ex  = $itor(sa) / $itor(sb);
            lo  = -(2.0 ** (N-1));
            hi  =  (2.0 ** (N-1)) - 1.0;       // saturation range of the integer part
            if (ex > hi) ex = hi;
            if (ex < lo) ex = lo;
            err = (got > ex) ? got - ex : ex - got;
            tol = REL_TOL * ((ex < 0) ? -ex : ex) + ABS_LSB / (2.0 ** EXT);
            rel = (ex == 0.0) ? 0.0 : err / ((ex < 0) ? -ex : ex);
            ok  = (cycles < 100) && !error && (err <= tol);
            if (ok && rel > max_rel && err > ABS_LSB / (2.0 ** EXT)) max_rel = rel;
            $display("[%0d] %0d-bit a=%0d b=%0d -> q=%0.9f exact=%0.9f relerr=%0.4f%% %s",
                     checked, N, sa, sb, got, ex, rel * 100.0, ok ? "OK" : "MISMATCH");
        end
        if (!ok) errors++;
    endtask

    // random signed value with a random magnitude (small and large quotients)
    function automatic logic [N-1:0] rnd_scaled();
        logic signed [N-1:0] v;
        v = rnd();
        v = v >>> $urandom_range(0, N-1);
        return v;
    endfunction

    initial begin
        logic [N-1:0] mn, mx, one, m1;
        logic [N-1:0] c [0:9];

        repeat (3) @(posedge clk);
        #1 rst_n = 1;

        mn = '0; mn[N-1] = 1'b1;               // -2^(N-1)
        mx = ~mn;                              // 2^(N-1)-1
        m1 = '1;                               // -1
        one = 1;
        c = '{'0, one, m1, mn, mx, 5, mn | one, mx - 1, 7, 100};

        foreach (c[i]) foreach (c[j])
            run(c[i], c[j]);                   // includes x/0 and 0/x

        for (int r = 0; r < 500; r++)
            run(rnd_scaled(), rnd_scaled());

        if (errors == 0 && checked > 0)
            $display("PASS: %0d divisions checked (N=%0d), max observed rel. error %0.3f%%.",
                     checked, N, max_rel * 100.0);
        else
            $display("FAILED: errors=%0d of %0d", errors, checked);
        $finish;
    end
endmodule
