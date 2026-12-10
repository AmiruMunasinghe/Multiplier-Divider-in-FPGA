// ============================================================================
// Baseline modules using built-in SystemVerilog '*' and '/' operators
// For apples-to-apples LE, DSP, and latency comparison in Quartus Prime.
// ============================================================================

// 1. Built-in '*' signed multiplier
module baseline_mult #(
    parameter int N = 32
) (
    input  logic [N-1:0]   a,
    input  logic [N-1:0]   b,
    output logic [2*N-1:0] product
);
    assign product = $signed(a) * $signed(b);
endmodule

// 2. Built-in '/' signed fixed-point divider (Q(N).(EXT))
module baseline_div #(
    parameter int N   = 32,
    parameter int EXT = 32
) (
    input  logic [N-1:0]     dividend,
    input  logic [N-1:0]     divisor,
    output logic             error,
    output logic [N+EXT-1:0] quotient
);
    logic signed [N+EXT-1:0] num, den;
    assign num      = {$signed(dividend), {EXT{1'b0}}};
    assign den      = {{EXT{divisor[N-1]}}, divisor};
    assign error    = (divisor == '0);
    assign quotient = error ? '0 : (num / den);
endmodule

// 3. Built-in '*' and '+' signed matrix multiplier (M x M, N-bit elements)
module baseline_matrix_mult #(
    parameter int M = 3,
    parameter int N = 8
) (
    input  logic [M*M*N-1:0]               A,
    input  logic [M*M*N-1:0]               B,
    output logic [M*M*(2*N+$clog2(M))-1:0] C
);
    localparam int ACCW = 2 * N + $clog2(M);

    always_comb begin
        logic signed [ACCW-1:0] acc;
        logic signed [N-1:0]    ea, eb;
        logic signed [2*N-1:0]  prod;
        for (int i = 0; i < M; i++) begin
            for (int j = 0; j < M; j++) begin
                acc = '0;
                for (int k = 0; k < M; k++) begin
                    ea   = A[(i*M + k)*N +: N];
                    eb   = B[(k*M + j)*N +: N];
                    prod = ea * eb;
                    acc  = acc + {{(ACCW - 2*N){prod[2*N-1]}}, prod};
                end
                C[(i*M + j)*ACCW +: ACCW] = acc;
            end
        end
    end
endmodule
