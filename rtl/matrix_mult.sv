// ============================================================================
// Parameterized Pipelined Signed Matrix Multiplier  C = A x B  (M x M)
//   M : matrix dimension (3, 5, 7, ...)       N : element width (8,16,32,...)
//   Elements are N-bit two's complement. Each C[i][j] = sum_k A[i][k]*B[k][j]
//   is ACCW = 2N + clog2(M) bits wide (no overflow possible).
//
//   Products   : wallace_mult (4-stage pipelined signed Wallace multiplier)
//   Accumulate : wallace_row_reduce (row-wise 3:2 Wallace layers)
//   Final add  : brent_kung_adder -> registered output (Stage 5)
//   Total latency = 5 clock cycles (4 in wallace_mult + 1 accumulate/add),
//   throughput = 1 full M x M matrix product per clock cycle.
//
//   Packing: A[(i*M + j)*N +: N]       = A[i][j]   (row-major), same for B
//            C[(i*M + j)*ACCW +: ACCW] = C[i][j]
// ============================================================================
module matrix_mult #(
    parameter int M = 3,
    parameter int N = 8
) (
    input  logic                           clk,
    input  logic                           rst_n,
    input  logic                           valid_in,
    input  logic [M*M*N-1:0]               A,
    input  logic [M*M*N-1:0]               B,
    output logic                           valid_out,
    output logic [M*M*(2*N+$clog2(M))-1:0] C
);

    localparam int ACCW = 2 * N + $clog2(M);

    genvar i, j, k;

    logic [M*M*ACCW-1:0] c_comb;
    logic                mul_valid_out;

    generate
        for (i = 0; i < M; i = i + 1) begin : g_row
            for (j = 0; j < M; j = j + 1) begin : g_col

                logic [M*ACCW-1:0] rows_flat;
                logic [ACCW-1:0]   ra, rb_, sum;

                // M pipelined 4-stage products for one dot product
                for (k = 0; k < M; k = k + 1) begin : g_k
                    logic [N-1:0]   a_ik, b_kj;
                    logic [2*N-1:0] prod;
                    logic           v_unused;

                    assign a_ik = A[(i*M + k)*N +: N];
                    assign b_kj = B[(k*M + j)*N +: N];

                    if (i == 0 && j == 0 && k == 0) begin : g_mul_v
                        wallace_mult #(.N(N)) u_mul (
                            .clk       (clk),
                            .rst_n     (rst_n),
                            .valid_in  (valid_in),
                            .a         (a_ik),
                            .b         (b_kj),
                            .valid_out (mul_valid_out),
                            .product   (prod)
                        );
                    end else begin : g_mul_nv
                        wallace_mult #(.N(N)) u_mul (
                            .clk       (clk),
                            .rst_n     (rst_n),
                            .valid_in  (valid_in),
                            .a         (a_ik),
                            .b         (b_kj),
                            .valid_out (v_unused),
                            .product   (prod)
                        );
                    end

                    // Sign-extend the product to the accumulator width
                    assign rows_flat[k*ACCW +: ACCW] =
                        {{(ACCW - 2*N){prod[2*N-1]}}, prod};
                end

                // Wallace row-wise accumulation: M rows -> 2 rows
                wallace_row_reduce #(.ROWS(M), .W(ACCW)) u_acc (
                    .rows_flat (rows_flat),
                    .row_a     (ra),
                    .row_b     (rb_)
                );

                // Brent-Kung final addition
                brent_kung_adder #(.WIDTH(ACCW)) u_add (
                    .a   (ra),
                    .b   (rb_),
                    .sum (sum)
                );

                assign c_comb[(i*M + j)*ACCW +: ACCW] = sum;
            end
        end
    endgenerate

    // Stage 5: Output register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            C         <= '0;
            valid_out <= 1'b0;
        end else begin
            C         <= c_comb;
            valid_out <= mul_valid_out;
        end
    end

endmodule
