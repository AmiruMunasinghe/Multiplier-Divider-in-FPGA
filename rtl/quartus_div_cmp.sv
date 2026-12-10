// ============================================================================
// Standalone Quartus Tool-Generated Signed Divider (q = a / b)
// For Fmax, Latency, and LE comparison against goldschmidt_divider.
//
// Parameters:
//   N           : operand width (default 32)
//   EXT         : fractional bits (default 32 to match goldschmidt_divider Q32.32;
//                 set EXT = 0 for plain integer division a / b)
//   PIPE_STAGES : pipeline register stages after '/' (default 1 -> Latency = 1000/Fmax)
// ============================================================================
module quartus_div_cmp #(
    parameter int N           = 32,
    parameter int EXT         = 32,
    parameter int PIPE_STAGES = 1
) (
    input  logic                      clk,
    input  logic                      rst_n,
    input  logic signed [N-1:0]       a,       // dividend
    input  logic signed [N-1:0]       b,       // divisor
    output logic                      error,   // 1 if divisor == 0
    output logic signed [N+EXT-1:0]   q        // quotient
);

    logic signed [N-1:0]     a_r, b_r;
    logic signed [N+EXT-1:0] q_comb;
    logic                    err_comb;
    logic signed [N+EXT-1:0] pipe_q   [0:PIPE_STAGES-1];
    logic                    pipe_err [0:PIPE_STAGES-1];

    // Input registers (so TimeQuest measures clean reg-to-reg Fmax)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_r <= '0;
            b_r <= '0;
        end else begin
            a_r <= a;
            b_r <= b;
        end
    end

    // Tool-generated signed division using '/'
    assign err_comb = (b_r == '0);

    generate
        if (EXT == 0) begin : g_int_div
            assign q_comb = err_comb ? '0 : (a_r / b_r);
        end else begin : g_fix_div
            logic signed [N+EXT-1:0] num, den;
            assign num    = {a_r, {EXT{1'b0}}};
            assign den    = {{EXT{b_r[N-1]}}, b_r};
            assign q_comb = err_comb ? '0 : (num / den);
        end
    endgenerate

    // Output / pipeline registers
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < PIPE_STAGES; i++) begin
                pipe_q[i]   <= '0;
                pipe_err[i] <= 1'b0;
            end
        end else begin
            pipe_q[0]   <= q_comb;
            pipe_err[0] <= err_comb;
            for (int i = 1; i < PIPE_STAGES; i++) begin
                pipe_q[i]   <= pipe_q[i-1];
                pipe_err[i] <= pipe_err[i-1];
            end
        end
    end

    assign q     = pipe_q[PIPE_STAGES-1];
    assign error = pipe_err[PIPE_STAGES-1];

endmodule
