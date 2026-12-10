// ============================================================================
// Registered Benchmark Wrappers for Quartus Prime Timing (Fmax/Latency) & Area
//
// Registers all inputs and outputs so TimeQuest measures clean reg-to-reg
// critical path delay without I/O pin delay distortion.
//
//   bench_mult_wrapper   : CUSTOM=1 -> 4-stage wallace_mult (4 cycles)
//                          CUSTOM=0 -> Quartus '*' baseline_mult (1 cycle)
//   bench_div_wrapper    : CUSTOM=1 -> goldschmidt_divider (11 cycles)
//                          CUSTOM=0 -> Quartus '/' baseline_div (1 cycle)
//   bench_matrix_wrapper : CUSTOM=1 -> 5-stage matrix_mult (5 cycles)
//                          CUSTOM=0 -> Quartus '*'/'+' baseline_matrix_mult (1 cycle)
// ============================================================================
module bench_mult_wrapper #(
    parameter int N      = 32,
    parameter bit CUSTOM = 1    // 1 = 4-stage wallace_mult, 0 = Quartus '*'
) (
    input  logic           clk,
    input  logic           rst_n,
    input  logic           valid_in,
    input  logic [N-1:0]   a,
    input  logic [N-1:0]   b,
    output logic           valid_out,
    output logic [2*N-1:0] product
);
    logic         valid_r;
    logic [N-1:0] a_r, b_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_r <= 1'b0;
            a_r     <= '0;
            b_r     <= '0;
        end else begin
            valid_r <= valid_in;
            a_r     <= a;
            b_r     <= b;
        end
    end

    generate
        if (CUSTOM) begin : g_custom
            // 4 internal pipeline stages; output is already registered
            wallace_mult #(.N(N)) u_dut (
                .clk       (clk),
                .rst_n     (rst_n),
                .valid_in  (valid_r),
                .a         (a_r),
                .b         (b_r),
                .valid_out (valid_out),
                .product   (product)
            );
        end else begin : g_base
            logic [2*N-1:0] prod_c;
            baseline_mult #(.N(N)) u_dut (.a(a_r), .b(b_r), .product(prod_c));
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    product   <= '0;
                    valid_out <= 1'b0;
                end else begin
                    product   <= prod_c;
                    valid_out <= valid_r;
                end
            end
        end
    endgenerate
endmodule

module bench_div_wrapper #(
    parameter int N      = 32,
    parameter int EXT    = 32,
    parameter bit CUSTOM = 1    // 1 = goldschmidt_divider, 0 = Quartus '/'
) (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             start,
    input  logic [N-1:0]     dividend,
    input  logic [N-1:0]     divisor,
    output logic             busy,
    output logic             done,
    output logic             error,
    output logic [N+EXT-1:0] quotient
);
    logic             start_r;
    logic [N-1:0]     dvd_r, dvs_r;

    always_ff @(posedge clk) begin
        start_r <= start;
        dvd_r   <= dividend;
        dvs_r   <= divisor;
    end

    generate
        if (CUSTOM) begin : g_custom
            goldschmidt_divider #(.N(N), .EXT(EXT)) u_dut (
                .clk      (clk),
                .rst_n    (rst_n),
                .start    (start_r),
                .dividend (dvd_r),
                .divisor  (dvs_r),
                .busy     (busy),
                .done     (done),
                .error    (error),
                .quotient (quotient)
            );
        end else begin : g_base
            logic             err_c;
            logic [N+EXT-1:0] quo_c;
            baseline_div #(.N(N), .EXT(EXT)) u_dut (
                .dividend (dvd_r),
                .divisor  (dvs_r),
                .error    (err_c),
                .quotient (quo_c)
            );
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    quotient <= '0;
                    error    <= 1'b0;
                    done     <= 1'b0;
                    busy     <= 1'b0;
                end else begin
                    quotient <= quo_c;
                    error    <= err_c;
                    done     <= start_r;
                    busy     <= 1'b0;
                end
            end
        end
    endgenerate
endmodule

module bench_matrix_wrapper #(
    parameter int M      = 3,
    parameter int N      = 8,
    parameter bit CUSTOM = 1    // 1 = 5-stage matrix_mult, 0 = Quartus '*'/'+'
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
    logic             valid_r;
    logic [M*M*N-1:0] A_r, B_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_r <= 1'b0;
            A_r     <= '0;
            B_r     <= '0;
        end else begin
            valid_r <= valid_in;
            A_r     <= A;
            B_r     <= B;
        end
    end

    generate
        if (CUSTOM) begin : g_custom
            matrix_mult #(.M(M), .N(N)) u_dut (
                .clk       (clk),
                .rst_n     (rst_n),
                .valid_in  (valid_r),
                .A         (A_r),
                .B         (B_r),
                .valid_out (valid_out),
                .C         (C)
            );
        end else begin : g_base
            logic [M*M*ACCW-1:0] C_c;
            baseline_matrix_mult #(.M(M), .N(N)) u_dut (.A(A_r), .B(B_r), .C(C_c));
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    C         <= '0;
                    valid_out <= 1'b0;
                end else begin
                    C         <= C_c;
                    valid_out <= valid_r;
                end
            end
        end
    endgenerate
endmodule
