// ============================================================================
// Standalone Altera DE2-115 Matrix Multiplier Demo (3x3 / 5x5 / 7x7) via ISSP
// Uses a single pipelined matrix_mult #(.M(7), .N(8)) with zero-masking
// outside the selected kernel size (3x3, 5x5, or 7x7).
//
// ISSP Instances (Tools -> In-System Sources and Probes Editor):
//   "KSIZ" : Source[1:0]  = Kernel size: 0 = 3x3, 1 = 5x5, 2 = 7x7
//   "ROWC" : Source[2:0]  = Row index (0..6) for reading & writing
//   "COLC" : Source[2:0]  = Col index (0..6) for reading & writing
//   "MVAL" : Source[7:0]  = Signed 8-bit value (-128..127) to write
//   "MCMD" : Source[3:0]  = {pre_tog, clr_tog, sel_B, wr_tog}
//                           bit 0 (wr_tog) : flip 0<->1 to write MVAL
//                           bit 1 (sel_B)  : 0 = write A, 1 = write B
//                           bit 2 (clr_tog): flip 0<->1 to zero A and B
//                           bit 3 (pre_tog): flip 0<->1 to load Identity x Ramp
//   "CURA" : Probe[7:0]   = Current stored A[ROWC][COLC] (Signed Decimal)
//   "CURB" : Probe[7:0]   = Current stored B[ROWC][COLC] (Signed Decimal)
//   "MATC" : Probe[18:0]  = Computed C[ROWC][COLC]       (Signed Decimal)
//   "MLAT" : Probe[7:0]   = Measured matrix_mult latency (5 clock cycles)
//
// DE2-115 Board Display:
//   HEX7      : Kernel size (3, 5, or 7)
//   HEX6      : ROWC (0..6)
//   HEX5      : COLC (0..6)
//   HEX4..0   : 20-bit sign-extended hex of C[ROWC][COLC]
//   LEDR[17:0]: Low 18 bits of C[ROWC][COLC]
//   LEDG[0]   : Sign bit of C[ROWC][COLC]
// ============================================================================
module de2_115_matrix_issp (
    input  logic        CLOCK_50,
    input  logic [3:0]  KEY,
    output logic [17:0] LEDR,
    output logic [8:0]  LEDG,
    output logic [6:0]  HEX0,
    output logic [6:0]  HEX1,
    output logic [6:0]  HEX2,
    output logic [6:0]  HEX3,
    output logic [6:0]  HEX4,
    output logic [6:0]  HEX5,
    output logic [6:0]  HEX6,
    output logic [6:0]  HEX7
);

    localparam int MAX_M = 7;
    localparam int N     = 8;
    localparam int ACCW  = 2 * N + $clog2(MAX_M); // 19 bits

    logic clk, rst_n;
    assign clk   = CLOCK_50;
    assign rst_n = KEY[0];

    // ------------------------------------------------------------------
    // ISSP Sources & Probes
    // ------------------------------------------------------------------
    logic [1:0]       ksiz_src;
    logic [2:0]       row_src, col_src;
    logic [7:0]       mval_src;
    logic [3:0]       mcmd_src;
    logic [7:0]       cur_a, cur_b, mat_lat_r;
    logic [ACCW-1:0]  cur_c;

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (0),
        .instance_id             ("KSIZ"),
        .probe_width             (0),
        .source_width            (2),
        .source_initial_value    ("0"),     // default 3x3
        .enable_metastability    ("YES")
    ) u_issp_ksiz (
        .source_clk (clk),
        .source     (ksiz_src)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (1),
        .instance_id             ("ROWC"),
        .probe_width             (0),
        .source_width            (3),
        .source_initial_value    ("0"),
        .enable_metastability    ("YES")
    ) u_issp_row (
        .source_clk (clk),
        .source     (row_src)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (2),
        .instance_id             ("COLC"),
        .probe_width             (0),
        .source_width            (3),
        .source_initial_value    ("0"),
        .enable_metastability    ("YES")
    ) u_issp_col (
        .source_clk (clk),
        .source     (col_src)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (3),
        .instance_id             ("MVAL"),
        .probe_width             (0),
        .source_width            (8),
        .source_initial_value    ("00"),
        .enable_metastability    ("YES")
    ) u_issp_val (
        .source_clk (clk),
        .source     (mval_src)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (4),
        .instance_id             ("MCMD"),
        .probe_width             (0),
        .source_width            (4),
        .source_initial_value    ("0"),
        .enable_metastability    ("YES")
    ) u_issp_cmd (
        .source_clk (clk),
        .source     (mcmd_src)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (5),
        .instance_id             ("CURA"),
        .probe_width             (8),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_cura (
        .probe (cur_a)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (6),
        .instance_id             ("CURB"),
        .probe_width             (8),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_curb (
        .probe (cur_b)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (7),
        .instance_id             ("MATC"),
        .probe_width             (ACCW),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_matc (
        .probe (cur_c)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (8),
        .instance_id             ("MLAT"),
        .probe_width             (8),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_mlat (
        .probe (mat_lat_r)
    );

    // ------------------------------------------------------------------
    // Active kernel dimension (3, 5, or 7)
    // ------------------------------------------------------------------
    logic [3:0] active_m;
    always_comb begin
        case (ksiz_src)
            2'd0:    active_m = 4'd3;
            2'd1:    active_m = 4'd5;
            default: active_m = 4'd7;
        endcase
    end

    logic [2:0] row_c, col_c;
    assign row_c = (row_src >= MAX_M) ? 3'd6 : row_src;
    assign col_c = (col_src >= MAX_M) ? 3'd6 : col_src;

    // ------------------------------------------------------------------
    // Stored 7x7 Matrices A and B (writable element-by-element via ISSP)
    // ------------------------------------------------------------------
    logic [N-1:0] matA [0:MAX_M-1][0:MAX_M-1];
    logic [N-1:0] matB [0:MAX_M-1][0:MAX_M-1];

    logic       wr_prev, clr_prev, pre_prev;
    logic [1:0] ksiz_prev;
    logic       mat_start_pulse;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_prev         <= 1'b0;
            clr_prev        <= 1'b0;
            pre_prev        <= 1'b0;
            ksiz_prev       <= 2'd0;
            mat_start_pulse <= 1'b1; // trigger one initial computation
            // Default preset: A = Identity, B[i][j] = i*7 + j + 1
            for (int r = 0; r < MAX_M; r++) begin
                for (int c = 0; c < MAX_M; c++) begin
                    matA[r][c] <= (r == c) ? 8'sd1 : 8'sd0;
                    matB[r][c] <= r * MAX_M + c + 1;
                end
            end
        end else begin
            wr_prev         <= mcmd_src[0];
            clr_prev        <= mcmd_src[2];
            pre_prev        <= mcmd_src[3];
            ksiz_prev       <= ksiz_src;
            mat_start_pulse <= 1'b0;

            if (mcmd_src[2] != clr_prev) begin
                // Clear all entries to 0
                for (int r = 0; r < MAX_M; r++)
                    for (int c = 0; c < MAX_M; c++) begin
                        matA[r][c] <= 8'sd0;
                        matB[r][c] <= 8'sd0;
                    end
                mat_start_pulse <= 1'b1;
            end else if (mcmd_src[3] != pre_prev) begin
                // Reload Identity x Ramp preset
                for (int r = 0; r < MAX_M; r++)
                    for (int c = 0; c < MAX_M; c++) begin
                        matA[r][c] <= (r == c) ? 8'sd1 : 8'sd0;
                        matB[r][c] <= r * MAX_M + c + 1;
                    end
                mat_start_pulse <= 1'b1;
            end else if (mcmd_src[0] != wr_prev) begin
                // Write single element into A (sel_B=0) or B (sel_B=1)
                if (mcmd_src[1] == 1'b0) matA[row_c][col_c] <= mval_src;
                else                     matB[row_c][col_c] <= mval_src;
                mat_start_pulse <= 1'b1;
            end else if (ksiz_src != ksiz_prev) begin
                mat_start_pulse <= 1'b1;
            end
        end
    end

    // Zero-mask outside active_m x active_m and pack row-major for matrix_mult
    logic [MAX_M*MAX_M*N-1:0]    A_flat, B_flat;
    logic [MAX_M*MAX_M*ACCW-1:0] C_flat, C_latched;
    logic                        mat_valid_out;

    always_comb begin
        for (int r = 0; r < MAX_M; r++) begin
            for (int c = 0; c < MAX_M; c++) begin
                if ((r < active_m) && (c < active_m)) begin
                    A_flat[(r*MAX_M + c)*N +: N] = matA[r][c];
                    B_flat[(r*MAX_M + c)*N +: N] = matB[r][c];
                end else begin
                    A_flat[(r*MAX_M + c)*N +: N] = 8'd0;
                    B_flat[(r*MAX_M + c)*N +: N] = 8'd0;
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // Pipelined 7x7 Matrix Multiplier (4-stage Wallace + 1-stage Acc = 5 cycles)
    // ------------------------------------------------------------------
    matrix_mult #(
        .M (MAX_M),
        .N (N)
    ) u_matrix_mult (
        .clk       (clk),
        .rst_n     (rst_n),
        .valid_in  (mat_start_pulse),
        .A         (A_flat),
        .B         (B_flat),
        .valid_out (mat_valid_out),
        .C         (C_flat)
    );

    // Measure exact cycle latency & latch C when valid_out pulses
    logic [7:0] mat_cyc_cnt;
    logic       mat_measuring;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            C_latched     <= '0;
            mat_lat_r     <= '0;
            mat_cyc_cnt   <= '0;
            mat_measuring <= 1'b0;
        end else begin
            if (mat_start_pulse) begin
                mat_cyc_cnt   <= 8'd1;
                mat_measuring <= 1'b1;
            end else if (mat_measuring) begin
                mat_cyc_cnt <= mat_cyc_cnt + 8'd1;
            end

            if (mat_valid_out) begin
                C_latched     <= C_flat;
                mat_lat_r     <= mat_cyc_cnt;
                mat_measuring <= 1'b0;
            end
        end
    end

    // Readback probes for selected (row_c, col_c)
    assign cur_a = ((row_c < active_m) && (col_c < active_m)) ? matA[row_c][col_c] : 8'd0;
    assign cur_b = ((row_c < active_m) && (col_c < active_m)) ? matB[row_c][col_c] : 8'd0;
    assign cur_c = C_latched[(row_c * MAX_M + col_c) * ACCW +: ACCW];

    // ------------------------------------------------------------------
    // On-board HEX7..HEX0 & LED Display
    // ------------------------------------------------------------------
    logic [19:0] cur_c_sext;
    assign cur_c_sext = {cur_c[ACCW-1], cur_c};

    assign LEDR      = cur_c[17:0];
    assign LEDG[0]   = cur_c[ACCW-1];
    assign LEDG[2:1] = ksiz_src;
    assign LEDG[8:3] = 6'b0;

    mat_hex7seg u_h7 (.hex(active_m),           .seg(HEX7)); // 3, 5, or 7
    mat_hex7seg u_h6 (.hex({1'b0, row_c}),      .seg(HEX6));
    mat_hex7seg u_h5 (.hex({1'b0, col_c}),      .seg(HEX5));
    mat_hex7seg u_h4 (.hex(cur_c_sext[19:16]),  .seg(HEX4));
    mat_hex7seg u_h3 (.hex(cur_c_sext[15:12]),  .seg(HEX3));
    mat_hex7seg u_h2 (.hex(cur_c_sext[11:8]),   .seg(HEX2));
    mat_hex7seg u_h1 (.hex(cur_c_sext[7:4]),    .seg(HEX1));
    mat_hex7seg u_h0 (.hex(cur_c_sext[3:0]),    .seg(HEX0));

endmodule

module mat_hex7seg (
    input  logic [3:0] hex,
    output logic [6:0] seg
);
    always_comb begin
        case (hex)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0010000;
            4'hA: seg = 7'b0001000;
            4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;
            4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;
            4'hF: seg = 7'b0001110;
        endcase
    end
endmodule
