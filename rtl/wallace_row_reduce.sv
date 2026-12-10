// ============================================================================
// Row-wise Wallace reduction: ROWS rows of W bits -> 2 rows (carry-save)
//   rows_flat[r*W +: W] is row r.  Result: sum_row + carry_row == sum of rows
//   (mod 2^W).  Each layer groups 3 rows into a 3:2 compressor (sum, carry<<1).
// ============================================================================
module wallace_row_reduce #(
    parameter int ROWS = 5,
    parameter int W    = 16
) (
    input  logic [ROWS*W-1:0] rows_flat,
    output logic [W-1:0]      row_a,
    output logic [W-1:0]      row_b
);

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
        if (l > 0) r = rows_next(r);
        if (l > 1) r = rows_next(r);
        if (l > 2) r = rows_next(r);
        if (l > 3) r = rows_next(r);
        if (l > 4) r = rows_next(r);
        if (l > 5) r = rows_next(r);
        if (l > 6) r = rows_next(r);
        if (l > 7) r = rows_next(r);
        if (l > 8) r = rows_next(r);
        if (l > 9) r = rows_next(r);
        if (l > 10) r = rows_next(r);
        if (l > 11) r = rows_next(r);
        if (l > 12) r = rows_next(r);
        if (l > 13) r = rows_next(r);
        if (l > 14) r = rows_next(r);
        if (l > 15) r = rows_next(r);
        return r;
    endfunction

    localparam int NL = num_layers(ROWS);

    genvar r, l, g, k, p;

    logic [W-1:0] rb [0:NL][0:ROWS-1];

    generate
        for (r = 0; r < ROWS; r = r + 1) begin : g_in
            assign rb[0][r] = rows_flat[r*W +: W];
        end

        for (l = 0; l < NL; l = l + 1) begin : g_layer
            localparam int RIN  = rows_at(ROWS, l);
            localparam int G    = RIN / 3;
            localparam int REM  = RIN % 3;
            localparam int ROUT = rows_next(RIN);

            for (g = 0; g < G; g = g + 1) begin : g_csa
                logic [W-1:0] x, y, z, maj;
                assign x   = rb[l][3*g];
                assign y   = rb[l][3*g + 1];
                assign z   = rb[l][3*g + 2];
                assign maj = (x & y) | (x & z) | (y & z);

                assign rb[l+1][2*g]     = x ^ y ^ z;
                assign rb[l+1][2*g + 1] = {maj[W-2:0], 1'b0};
            end

            for (k = 0; k < REM; k = k + 1) begin : g_pass
                assign rb[l+1][2*G + k] = rb[l][3*G + k];
            end

            for (p = ROUT; p < ROWS; p = p + 1) begin : g_pad
                assign rb[l+1][p] = '0;
            end
        end
    endgenerate

    assign row_a = rb[NL][0];
    assign row_b = rb[NL][1];

endmodule
