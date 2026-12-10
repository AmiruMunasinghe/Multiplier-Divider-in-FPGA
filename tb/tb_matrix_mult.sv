`timescale 1ns/1ps
// Self-checking pipelined testbench for matrix_mult (5-stage: 4 wallace + 1 acc)
// Change M (3, 5, 7) and N (8, 16, ...) with parameters / vsim -GM=5 -GN=8.
module tb_matrix_mult;
    parameter int M = 3;
    parameter int N = 8;
    localparam int ACCW = 2 * N + $clog2(M);

    logic                clk = 0, rst_n = 0, valid_in = 0;
    logic [M*M*N-1:0]    A = '0, B = '0;
    wire                 valid_out;
    wire  [M*M*ACCW-1:0] C;

    matrix_mult #(.M(M), .N(N)) dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .valid_in  (valid_in),
        .A         (A),
        .B         (B),
        .valid_out (valid_out),
        .C         (C)
    );

    always #5 clk = ~clk;   // 100 MHz

    int errors = 0, tests = 0;

    function automatic logic signed [N-1:0] elem(input logic [M*M*N-1:0] X, input int i, input int j);
        return X[(i*M + j)*N +: N];
    endfunction

    function automatic logic signed [ACCW-1:0] celem(input logic [M*M*ACCW-1:0] X, input int i, input int j);
        return X[(i*M + j)*ACCW +: ACCW];
    endfunction

    task automatic print_matrix_n(input string name, input logic [M*M*N-1:0] X);
        string line;
        $display("  %s =", name);
        for (int i = 0; i < M; i++) begin
            line = "   ";
            for (int j = 0; j < M; j++)
                line = {line, $sformatf(" %8d", elem(X, i, j))};
            $display("%s", line);
        end
    endtask

    task automatic print_matrix_c(input string name, input logic [M*M*ACCW-1:0] X);
        string line;
        $display("  %s =", name);
        for (int i = 0; i < M; i++) begin
            line = "   ";
            for (int j = 0; j < M; j++)
                line = {line, $sformatf(" %12d", celem(X, i, j))};
            $display("%s", line);
        end
    endtask

    task automatic run(input string tag, input logic [M*M*N-1:0] a_in, input logic [M*M*N-1:0] b_in);
        logic [M*M*ACCW-1:0]    exp_c;
        logic signed [ACCW-1:0] acc, pa, pb;
        int bad, cyc;

        for (int i = 0; i < M; i++)
            for (int j = 0; j < M; j++) begin
                acc = '0;
                for (int k = 0; k < M; k++) begin
                    pa  = elem(a_in, i, k);
                    pb  = elem(b_in, k, j);
                    acc = acc + pa * pb;
                end
                exp_c[(i*M + j)*ACCW +: ACCW] = acc;
            end

        @(posedge clk); #1;
        A = a_in; B = b_in; valid_in = 1'b1;
        @(posedge clk); #1;
        valid_in = 1'b0;

        cyc = 1;
        while (!valid_out && cyc < 20) begin
            @(posedge clk); #1;
            cyc++;
        end

        tests++;
        bad = (!valid_out) || (C !== exp_c);
        $display("[%0d] %0dx%0d, %0d-bit (%0d cycles): %s  -> %s",
                 tests, M, M, N, cyc, tag, bad ? "MISMATCH" : "OK");
        if (tests <= 5 || bad) begin
            print_matrix_n("A", a_in);
            print_matrix_n("B", b_in);
            print_matrix_c("C (DUT)", C);
        end
        if (bad) begin
            errors++;
            print_matrix_c("C (expected)", exp_c);
        end
    endtask

    function automatic logic [M*M*N-1:0] rnd_mat();
        for (int e = 0; e < M*M; e++)
            for (int k = 0; k < N; k++)
                rnd_mat[e*N + k] = $urandom_range(0, 1);
    endfunction

    function automatic logic [M*M*N-1:0] fill(input logic [N-1:0] v);
        for (int e = 0; e < M*M; e++) fill[e*N +: N] = v;
    endfunction

    initial begin
        logic [N-1:0]     mn, mx;
        logic [M*M*N-1:0] ident, seq;

        repeat (3) @(posedge clk);
        #1 rst_n = 1'b1;

        mn = '0; mn[N-1] = 1'b1;
        mx = ~mn;

        ident = '0;
        for (int i = 0; i < M; i++) ident[(i*M + i)*N +: N] = 1;
        seq = '0;
        for (int e = 0; e < M*M; e++) seq[e*N +: N] = e - (M*M)/2;

        run("zeros x random",      '0, rnd_mat());
        run("identity x random",   ident, rnd_mat());
        run("sequence x sequence", seq, seq);
        run("all min x all min",   fill(mn), fill(mn));
        run("all max x all max",   fill(mx), fill(mx));
        run("all min x all max",   fill(mn), fill(mx));
        run("all -1 x all -1",     fill('1), fill('1));

        for (int r = 0; r < 50; r++)
            run("random", rnd_mat(), rnd_mat());

        if (errors == 0)
            $display("PASS: %0d matrix products checked (%0dx%0d, N=%0d, 5-stage).", tests, M, M, N);
        else
            $display("FAILED: %0d of %0d matrix products wrong.", errors, tests);
        $finish;
    end
endmodule
