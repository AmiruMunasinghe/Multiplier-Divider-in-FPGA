// ============================================================================
// Parameterized 4-Stage Pipelined Signed Wallace Multiplier (SystemVerilog)
//  - No '*' operator, no DSP blocks
//  - Row-wise Wallace reduction (3:2 CSA layers) + Brent-Kung final adder
//  - Width is a COMPILE-TIME parameter N (power of two, >= 8: 8/16/32/64/128)
//  - 4 balanced pipeline stages (latency = 4 clock cycles, throughput = 1/clk):
//      Stage 1: Partial products + first half of Wallace CSA layers
//      Stage 2: Second half of Wallace CSA layers -> 2 carry-save rows
//      Stage 3: Brent-Kung initial P/G + up-sweep prefix tree
//      Stage 4: Brent-Kung down-sweep prefix tree + final sum
// ============================================================================
module wallace_mult #(
    parameter int N = 32          // operand width (power of two, >= 8)
) (
    input  logic           clk,
    input  logic           rst_n,
    input  logic           valid_in,
    input  logic [N-1:0]   a,
    input  logic [N-1:0]   b,
    output logic           valid_out,
    output logic [2*N-1:0] product
);

    // ------------------------------------------------------------------
    // Static elaboration helpers (loop-free for Quartus Prime Lite)
    // ------------------------------------------------------------------
    localparam int COLS = 2 * N;
    localparam int R0   = N + 1;          // initial row count (N PP + 1 corr)
    localparam int LV   = $clog2(COLS);   // prefix levels per sweep
    localparam int TL   = 2 * LV - 1;     // total Brent-Kung levels

    function automatic int rows_next(input int r);
        return 2 * (r / 3) + (r % 3);
    endfunction

    function automatic int num_layers(input int r0);
        int r;
        int n;
        r = r0;
        n = 0;
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        if (r > 2) begin r = rows_next(r); n = n + 1; end
        return n;
    endfunction

    function automatic int rows_at(input int r0, input int l);
        int r;
        r = r0;
        if (l > 0)  r = rows_next(r);
        if (l > 1)  r = rows_next(r);
        if (l > 2)  r = rows_next(r);
        if (l > 3)  r = rows_next(r);
        if (l > 4)  r = rows_next(r);
        if (l > 5)  r = rows_next(r);
        if (l > 6)  r = rows_next(r);
        if (l > 7)  r = rows_next(r);
        if (l > 8)  r = rows_next(r);
        if (l > 9)  r = rows_next(r);
        if (l > 10) r = rows_next(r);
        if (l > 11) r = rows_next(r);
        if (l > 12) r = rows_next(r);
        if (l > 13) r = rows_next(r);
        if (l > 14) r = rows_next(r);
        if (l > 15) r = rows_next(r);
        return r;
    endfunction

    localparam int NL       = num_layers(R0);
    localparam int MID_L    = NL / 2;               // Stage 1 -> Stage 2 cut
    localparam int ROWS_MID = rows_at(R0, MID_L);   // active rows at Stage 1 reg

    // Quartus Prime Lite requires genvars declared outside for-headers
    genvar r, c, l, g, k, p, t, i;

    // ------------------------------------------------------------------
    // Valid pipeline (4 stages)
    // ------------------------------------------------------------------
    logic [3:0] valid_sr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) valid_sr <= 4'b0000;
        else        valid_sr <= {valid_sr[2:0], valid_in};
    end

    assign valid_out = valid_sr[3];

    // ------------------------------------------------------------------
    // STAGE 1: Partial products + Wallace layers 0 .. MID_L-1 -> Reg S1
    // ------------------------------------------------------------------
    logic [N-1:0] aq, bq;
    logic         saq;
    assign aq  = a;
    assign bq  = b;
    assign saq = a[N-1];

    logic [COLS-1:0] rb [0:MID_L][0:R0-1];
    logic [COLS-1:0] s1_reg [0:ROWS_MID-1];

    generate
        // Partial-product rows
        for (r = 0; r < N; r = r + 1) begin : g_pp
            logic neg;
            assign neg = (r == N - 1) ? 1'b1 : 1'b0;

            for (c = 0; c < COLS; c = c + 1) begin : g_c
                if (c >= r && c < r + N) begin : g_d
                    assign rb[0][r][c] = bq[r] & (aq[c - r] ^ neg);
                end else if (c == N + r) begin : g_e
                    assign rb[0][r][c] = ~(bq[r] & (saq ^ neg));
                end else begin : g_z
                    assign rb[0][r][c] = 1'b0;
                end
            end
        end

        // Correction row: +1 at column N, +bq[N-1] at column N-1
        for (c = 0; c < COLS; c = c + 1) begin : g_corr
            if (c == N) begin : g_one
                assign rb[0][N][c] = 1'b1;
            end else if (c == N - 1) begin : g_neg
                assign rb[0][N][c] = bq[N - 1];
            end else begin : g_zero
                assign rb[0][N][c] = 1'b0;
            end
        end

        // First half of Wallace CSA layers (0 .. MID_L-1)
        for (l = 0; l < MID_L; l = l + 1) begin : g_layer_s1
            localparam int RIN  = rows_at(R0, l);
            localparam int G    = RIN / 3;
            localparam int REM  = RIN % 3;
            localparam int ROUT = rows_next(RIN);

            for (g = 0; g < G; g = g + 1) begin : g_csa
                logic [COLS-1:0] x, y, z, maj;
                assign x   = rb[l][3*g];
                assign y   = rb[l][3*g + 1];
                assign z   = rb[l][3*g + 2];
                assign maj = (x & y) | (x & z) | (y & z);

                assign rb[l+1][2*g]     = x ^ y ^ z;
                assign rb[l+1][2*g + 1] = {maj[COLS-2:0], 1'b0};
            end

            for (k = 0; k < REM; k = k + 1) begin : g_pass
                assign rb[l+1][2*G + k] = rb[l][3*G + k];
            end

            for (p = ROUT; p < R0; p = p + 1) begin : g_pad
                assign rb[l+1][p] = '0;
            end
        end
    endgenerate

    // Pipeline Register Stage 1
    always_ff @(posedge clk) begin
        for (int idx = 0; idx < ROWS_MID; idx++) begin
            s1_reg[idx] <= rb[MID_L][idx];
        end
    end

    // ------------------------------------------------------------------
    // STAGE 2: Wallace layers MID_L .. NL-1 -> Reg S2 (ra_s2, rc_s2)
    // ------------------------------------------------------------------
    logic [COLS-1:0] rb2 [MID_L:NL][0:ROWS_MID-1];

    generate
        for (r = 0; r < ROWS_MID; r = r + 1) begin : g_s2_in
            assign rb2[MID_L][r] = s1_reg[r];
        end

        for (l = MID_L; l < NL; l = l + 1) begin : g_layer_s2
            localparam int RIN  = rows_at(R0, l);
            localparam int G    = RIN / 3;
            localparam int REM  = RIN % 3;
            localparam int ROUT = rows_next(RIN);

            for (g = 0; g < G; g = g + 1) begin : g_csa
                logic [COLS-1:0] x, y, z, maj;
                assign x   = rb2[l][3*g];
                assign y   = rb2[l][3*g + 1];
                assign z   = rb2[l][3*g + 2];
                assign maj = (x & y) | (x & z) | (y & z);

                assign rb2[l+1][2*g]     = x ^ y ^ z;
                assign rb2[l+1][2*g + 1] = {maj[COLS-2:0], 1'b0};
            end

            for (k = 0; k < REM; k = k + 1) begin : g_pass
                assign rb2[l+1][2*G + k] = rb2[l][3*G + k];
            end

            for (p = ROUT; p < ROWS_MID; p = p + 1) begin : g_pad
                assign rb2[l+1][p] = '0;
            end
        end
    endgenerate

    // Pipeline Register Stage 2
    logic [COLS-1:0] ra_s2, rc_s2;

    always_ff @(posedge clk) begin
        ra_s2 <= rb2[NL][0];
        rc_s2 <= rb2[NL][1];
    end

    // ------------------------------------------------------------------
    // STAGE 3: Brent-Kung initial P/G + up-sweep (0 .. LV-1) -> Reg S3
    // ------------------------------------------------------------------
    logic [COLS-1:0] p0_s3_comb;
    logic [COLS-1:0] pb [0:LV];
    logic [COLS-1:0] gb [0:LV];

    assign p0_s3_comb = ra_s2 ^ rc_s2;
    assign pb[0]      = p0_s3_comb;
    assign gb[0]      = ra_s2 & rc_s2;

    generate
        for (t = 0; t < LV; t = t + 1) begin : g_bk_up
            localparam int D = 1 << t;

            for (i = 0; i < COLS; i = i + 1) begin : g_i
                localparam bit ACT = (((i + 1) % (2 * D)) == 0);

                if (ACT) begin : g_op
                    assign gb[t+1][i] = gb[t][i] | (pb[t][i] & gb[t][i - D]);
                    assign pb[t+1][i] = pb[t][i] & pb[t][i - D];
                end else begin : g_pass
                    assign gb[t+1][i] = gb[t][i];
                    assign pb[t+1][i] = pb[t][i];
                end
            end
        end
    endgenerate

    // Pipeline Register Stage 3
    logic [COLS-1:0] p_s3_reg, g_s3_reg, p0_s3_reg;

    always_ff @(posedge clk) begin
        p_s3_reg  <= pb[LV];
        g_s3_reg  <= gb[LV];
        p0_s3_reg <= p0_s3_comb;
    end

    // ------------------------------------------------------------------
    // STAGE 4: Brent-Kung down-sweep (LV .. TL-1) + final sum -> Reg S4
    // ------------------------------------------------------------------
    logic [COLS-1:0] pb_dn [LV:TL];
    logic [COLS-1:0] gb_dn [LV:TL];

    assign pb_dn[LV] = p_s3_reg;
    assign gb_dn[LV] = g_s3_reg;

    generate
        for (t = LV; t < TL; t = t + 1) begin : g_bk_dn
            localparam int D = 1 << (2 * LV - 2 - t);

            for (i = 0; i < COLS; i = i + 1) begin : g_i
                localparam bit ACT = ((((i + 1) % (2 * D)) == D) && ((i + 1) >= 3 * D));

                if (ACT) begin : g_op
                    assign gb_dn[t+1][i] = gb_dn[t][i] | (pb_dn[t][i] & gb_dn[t][i - D]);
                    assign pb_dn[t+1][i] = pb_dn[t][i] & pb_dn[t][i - D];
                end else begin : g_pass
                    assign gb_dn[t+1][i] = gb_dn[t][i];
                    assign pb_dn[t+1][i] = pb_dn[t][i];
                end
            end
        end
    endgenerate

    // Pipeline Register Stage 4 (output register)
    logic [COLS-1:0] sum_comb;
    assign sum_comb = p0_s3_reg ^ {gb_dn[TL][COLS-2:0], 1'b0};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) product <= '0;
        else        product <= sum_comb;
    end

endmodule
