// ============================================================================
// Standalone Quartus Tool-Generated Signed Multiplier (c = a * b)
// For Fmax, Latency, and LE/DSP comparison against 4-stage wallace_mult.
//
// Parameters:
//   N           : operand width (default 32)
//   PIPE_STAGES : number of pipeline register stages after '*'
//                 1 = standard single-cycle c = a * b  (Latency = 1000/Fmax)
//                 4 = 4-stage pipelined (enable Register Retiming in Quartus
//                     for an apples-to-apples 4-stage comparison, Latency = 4000/Fmax)
//
// Note: Set "Auto DSP Block Replacement" = Off for LE-only comparison,
//       or On to compare against Cyclone IV E DSP blocks.
// ============================================================================
module quartus_mult_cmp #(
    parameter int N           = 32,
    parameter int PIPE_STAGES = 4
) (
    input  logic                  clk,
    input  logic                  rst_n,
    input  logic signed [N-1:0]   a,
    input  logic signed [N-1:0]   b,
    output logic signed [2*N-1:0] c
);

    logic signed [N-1:0]   a_r, b_r;
    logic signed [2*N-1:0] prod_comb;
    logic signed [2*N-1:0] pipe [0:PIPE_STAGES-1];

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

    // Tool-generated signed multiplication
    assign prod_comb = a_r * b_r;

    // Output / pipeline registers
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < PIPE_STAGES; i++)
                pipe[i] <= '0;
        end else begin
            pipe[0] <= prod_comb;
            for (int i = 1; i < PIPE_STAGES; i++)
                pipe[i] <= pipe[i-1];
        end
    end

    assign c = pipe[PIPE_STAGES-1];

endmodule
