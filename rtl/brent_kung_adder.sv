// ============================================================================
// Parameterized Brent-Kung parallel-prefix adder (combinational)
//   sum = a + b  (mod 2^WIDTH).  WIDTH need not be a power of two (internally
//   padded to the next power of two; padding is optimized away).
// ============================================================================
module brent_kung_adder #(
    parameter int WIDTH = 16
) (
    input  logic [WIDTH-1:0] a,
    input  logic [WIDTH-1:0] b,
    output logic [WIDTH-1:0] sum
);

    localparam int LV   = (WIDTH <= 1) ? 1 : $clog2(WIDTH);  // levels per sweep
    localparam int PADW = 1 << LV;                          // padded width
    localparam int TL   = 2 * LV - 1;                       // total BK levels

    genvar t, i;

    logic [PADW-1:0] ap, bp, p0;
    logic [PADW-1:0] pb [0:TL];
    logic [PADW-1:0] gb [0:TL];

    assign ap    = a;     // implicit zero-extension to PADW
    assign bp    = b;
    assign p0    = ap ^ bp;
    assign pb[0] = p0;
    assign gb[0] = ap & bp;

    generate
        for (t = 0; t < TL; t = t + 1) begin : g_bk
            // Up-sweep for t < LV, down-sweep afterwards
            localparam int D = (t < LV) ? (1 << t) : (1 << (2*LV - 2 - t));

            for (i = 0; i < PADW; i = i + 1) begin : g_i
                localparam bit ACT = (t < LV)
                    ? (((i + 1) % (2 * D)) == 0)
                    : ((((i + 1) % (2 * D)) == D) && ((i + 1) >= 3 * D));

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

    logic [PADW-1:0] sum_p;
    assign sum_p = p0 ^ {gb[TL][PADW-2:0], 1'b0};
    assign sum   = sum_p[WIDTH-1:0];

endmodule
