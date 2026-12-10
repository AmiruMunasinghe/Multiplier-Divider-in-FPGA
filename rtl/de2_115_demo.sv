// ============================================================================
// Altera DE2-115 (EP4CE115F29C7) Interactive Hardware Demo with PC Control
// via Quartus In-System Sources and Probes (ISSP) over USB-Blaster JTAG.
//
// ISSP Instances (Tools -> In-System Sources and Probes Editor):
//   "OP_A" : Source[7:0]  = Signed 8-bit operand A / dividend (init = 5)
//   "OP_B" : Source[7:0]  = Signed 8-bit operand B / divisor  (init = 7)
//   "CTRL" : Source[7:0]  = {mat_idx[3:0], mat_preset[1:0], mode[1:0]}
//                           mode: 0=Mult, 1=Div, 2=3x3 Matrix, 3=Live Check
//            Probe[7:0]   = {match_ok, 4'b0, div_err, div_done, div_busy}
//   "MULT" : Probe[15:0]  = 16-bit signed 4-stage wallace_mult product
//   "MLAT" : Probe[7:0]   = Measured multiplier latency in clock cycles (4)
//   "DIVQ" : Probe[23:0]  = 24-bit signed Q8.16 goldschmidt_divider quotient
//   "DLAT" : Probe[7:0]   = Measured divider latency in clock cycles (11)
//   "MATC" : Probe[17:0]  = 18-bit signed 3x3 matrix output element C[i][j]
// ============================================================================
module de2_115_demo (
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

    logic clk, rst_n;
    assign clk   = CLOCK_50;
    assign rst_n = KEY[0];

    // ------------------------------------------------------------------
    // In-System Sources and Probes (ISSP) — PC control & live readback
    // ------------------------------------------------------------------
    logic [7:0]  op_a, op_b, ctrl_src, status_probe;
    logic [15:0] mult_prod, mult_prod_r;
    logic [7:0]  mult_lat_r;
    logic [23:0] div_quo_r;
    logic [7:0]  div_lat_r;
    logic [17:0] mat_elem;

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (0),
        .instance_id             ("OP_A"),
        .probe_width             (0),
        .source_width            (8),
        .source_initial_value    ("05"),
        .enable_metastability    ("YES")
    ) u_issp_a (
        .source_clk (clk),
        .source     (op_a)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (1),
        .instance_id             ("OP_B"),
        .probe_width             (0),
        .source_width            (8),
        .source_initial_value    ("07"),
        .enable_metastability    ("YES")
    ) u_issp_b (
        .source_clk (clk),
        .source     (op_b)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (2),
        .instance_id             ("CTRL"),
        .probe_width             (8),
        .source_width            (8),
        .source_initial_value    ("00"),
        .enable_metastability    ("YES")
    ) u_issp_ctrl (
        .source_clk (clk),
        .source     (ctrl_src),
        .probe      (status_probe)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (3),
        .instance_id             ("MULT"),
        .probe_width             (16),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_mult (
        .probe (mult_prod_r)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (4),
        .instance_id             ("MLAT"),
        .probe_width             (8),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_mlat (
        .probe (mult_lat_r)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (5),
        .instance_id             ("DIVQ"),
        .probe_width             (24),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_divq (
        .probe (div_quo_r)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (6),
        .instance_id             ("DLAT"),
        .probe_width             (8),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_dlat (
        .probe (div_lat_r)
    );

    altsource_probe #(
        .sld_auto_instance_index ("YES"),
        .sld_instance_index      (7),
        .instance_id             ("MATC"),
        .probe_width             (18),
        .source_width            (0),
        .enable_metastability    ("NO")
    ) u_issp_matc (
        .probe (mat_elem)
    );

    logic [1:0] demo_mode, mat_preset;
    logic [3:0] mat_idx_raw;
    assign demo_mode   = ctrl_src[1:0];
    assign mat_preset  = ctrl_src[3:2];
    assign mat_idx_raw = ctrl_src[7:4];

    // ------------------------------------------------------------------
    // Shared operand-change detector (auto-triggers both Mult and Div)
    // ------------------------------------------------------------------
    logic [7:0] op_a_prev, op_b_prev;
    logic       op_changed;
    logic       div_pending, div_start_pulse;
    logic       mult_start_pulse, mult_valid_out, mult_measuring;
    logic [7:0] mult_cyc_cnt;

    assign op_changed = (op_a != op_a_prev) || (op_b != op_b_prev);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            op_a_prev        <= 8'hFF;
            op_b_prev        <= 8'hFF;
            div_pending      <= 1'b1;
            div_start_pulse  <= 1'b0;
            mult_start_pulse <= 1'b1; // one initial pulse after reset
        end else begin
            op_a_prev        <= op_a;
            op_b_prev        <= op_b;
            div_start_pulse  <= 1'b0;
            mult_start_pulse <= op_changed;

            if (op_changed) begin
                div_pending <= 1'b1;
            end else if (div_pending && !div_busy) begin
                div_start_pulse <= 1'b1;
                div_pending     <= 1'b0;
            end
        end
    end

    // ------------------------------------------------------------------
    // 1. Custom 4-Stage Pipelined 8x8 Signed Wallace Multiplier
    // ------------------------------------------------------------------
    wallace_mult #(.N(8)) u_wallace_mult (
        .clk       (clk),
        .rst_n     (rst_n),
        .valid_in  (mult_start_pulse),
        .a         (op_a),
        .b         (op_b),
        .valid_out (mult_valid_out),
        .product   (mult_prod)
    );

    // Measure exact cycle latency of wallace_mult (will latch 4)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mult_prod_r    <= '0;
            mult_lat_r     <= '0;
            mult_cyc_cnt   <= '0;
            mult_measuring <= 1'b0;
        end else begin
            if (mult_start_pulse) begin
                mult_cyc_cnt   <= 8'd1;
                mult_measuring <= 1'b1;
            end else if (mult_measuring) begin
                mult_cyc_cnt <= mult_cyc_cnt + 8'd1;
            end

            if (mult_valid_out) begin
                mult_prod_r    <= mult_prod;
                mult_lat_r     <= mult_cyc_cnt;
                mult_measuring <= 1'b0;
            end
        end
    end

    // Reference '*' for live verification mode (mode = 3)
    logic signed [15:0] ref_prod;
    logic               match_ok;
    assign ref_prod = $signed(op_a) * $signed(op_b);
    assign match_ok = (mult_prod_r == ref_prod);

    // ------------------------------------------------------------------
    // 2. Custom 8-bit Signed Fixed-Point Divider (Q8.16 -> 24-bit)
    // ------------------------------------------------------------------
    localparam int DIV_N   = 8;
    localparam int DIV_EXT = 16;

    logic                     div_busy, div_done, div_err;
    logic [DIV_N+DIV_EXT-1:0] div_quo;
    logic                     div_done_latched, div_err_latched;
    logic [7:0]               div_cyc_cnt;

    goldschmidt_divider #(
        .N   (DIV_N),
        .EXT (DIV_EXT)
    ) u_divider (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (div_start_pulse),
        .dividend (op_a),
        .divisor  (op_b),
        .busy     (div_busy),
        .done     (div_done),
        .error    (div_err),
        .quotient (div_quo)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            div_quo_r        <= '0;
            div_done_latched <= 1'b0;
            div_err_latched  <= 1'b0;
            div_cyc_cnt      <= '0;
            div_lat_r        <= '0;
        end else begin
            if (div_start_pulse && !div_busy) begin
                div_done_latched <= 1'b0;
                div_err_latched  <= 1'b0;
                div_cyc_cnt      <= 8'd1;
            end else if (div_busy) begin
                div_cyc_cnt <= div_cyc_cnt + 8'd1;
            end

            if (div_done) begin
                div_quo_r        <= div_quo;
                div_done_latched <= 1'b1;
                div_err_latched  <= div_err;
                div_lat_r        <= div_cyc_cnt;
            end
        end
    end

    assign status_probe = {match_ok, 4'b0000, div_err_latched, div_done_latched, div_busy};

    // ------------------------------------------------------------------
    // 3. Custom 3x3 Signed Matrix Multiplier (8-bit elements -> 18-bit C)
    // ------------------------------------------------------------------
    localparam int MAT_M    = 3;
    localparam int MAT_N    = 8;
    localparam int MAT_ACCW = 2 * MAT_N + $clog2(MAT_M); // 18 bits

    logic [MAT_M*MAT_M*MAT_N-1:0]    mat_a, mat_b;
    logic [MAT_M*MAT_M*MAT_ACCW-1:0] mat_c;
    logic                            mat_vout_unused;

    always_comb begin
        case (mat_preset)
            2'b00: begin
                mat_a = {8'sd1, 8'sd0, 8'sd0,
                         8'sd0, 8'sd1, 8'sd0,
                         8'sd0, 8'sd0, 8'sd1};
                mat_b = {8'sd9, 8'sd8, 8'sd7,
                         8'sd6, 8'sd5, 8'sd4,
                         8'sd3, 8'sd2, 8'sd1};
            end
            2'b01: begin
                mat_a = {8'sd9, 8'sd8, 8'sd7,
                         8'sd6, 8'sd5, 8'sd4,
                         8'sd3, 8'sd2, 8'sd1};
                mat_b = {8'sd1,  8'sd2, -8'sd1,
                         8'sd0, -8'sd1,  8'sd2,
                        -8'sd1,  8'sd0,  8'sd1};
            end
            2'b10: begin
                mat_a = {-8'sd5,  8'sd4, -8'sd3,
                          8'sd2, -8'sd1,  8'sd6,
                         -8'sd7,  8'sd8, -8'sd9};
                mat_b = { 8'sd3, -8'sd2,  8'sd1,
                         -8'sd4,  8'sd5, -8'sd6,
                          8'sd7, -8'sd8,  8'sd9};
            end
            default: begin
                mat_a = {9{8'sd50}};
                mat_b = {9{-8'sd20}};
            end
        endcase
    end

    matrix_mult #(
        .M (MAT_M),
        .N (MAT_N)
    ) u_matrix_mult (
        .clk       (clk),
        .rst_n     (rst_n),
        .valid_in  (1'b1),
        .A         (mat_a),
        .B         (mat_b),
        .valid_out (mat_vout_unused),
        .C         (mat_c)
    );

    logic [3:0] mat_idx, mat_row, mat_col;

    always_comb begin
        mat_idx = (mat_idx_raw > 4'd8) ? 4'd8 : mat_idx_raw;
        case (mat_idx)
            4'd0: begin mat_row = 4'd0; mat_col = 4'd0; mat_elem = mat_c[0*MAT_ACCW +: MAT_ACCW]; end
            4'd1: begin mat_row = 4'd0; mat_col = 4'd1; mat_elem = mat_c[1*MAT_ACCW +: MAT_ACCW]; end
            4'd2: begin mat_row = 4'd0; mat_col = 4'd2; mat_elem = mat_c[2*MAT_ACCW +: MAT_ACCW]; end
            4'd3: begin mat_row = 4'd1; mat_col = 4'd0; mat_elem = mat_c[3*MAT_ACCW +: MAT_ACCW]; end
            4'd4: begin mat_row = 4'd1; mat_col = 4'd1; mat_elem = mat_c[4*MAT_ACCW +: MAT_ACCW]; end
            4'd5: begin mat_row = 4'd1; mat_col = 4'd2; mat_elem = mat_c[5*MAT_ACCW +: MAT_ACCW]; end
            4'd6: begin mat_row = 4'd2; mat_col = 4'd0; mat_elem = mat_c[6*MAT_ACCW +: MAT_ACCW]; end
            4'd7: begin mat_row = 4'd2; mat_col = 4'd1; mat_elem = mat_c[7*MAT_ACCW +: MAT_ACCW]; end
            default: begin mat_row = 4'd2; mat_col = 4'd2; mat_elem = mat_c[8*MAT_ACCW +: MAT_ACCW]; end
        endcase
    end

    // ------------------------------------------------------------------
    // On-board HEX7..HEX0 & LED Display (mirrors ISSP state live)
    // ------------------------------------------------------------------
    logic [3:0]  h0, h1, h2, h3, h4, h5, h6, h7;
    logic [19:0] mat_elem_sext;
    assign mat_elem_sext = {{2{mat_elem[MAT_ACCW-1]}}, mat_elem};

    always_comb begin
        LEDR = '0;
        LEDG = '0;
        LEDG[5:4] = demo_mode;
        LEDG[7]   = match_ok;

        h7 = 4'h0; h6 = 4'h0; h5 = 4'h0; h4 = 4'h0;
        h3 = 4'h0; h2 = 4'h0; h1 = 4'h0; h0 = 4'h0;

        case (demo_mode)
            2'b00: begin
                h7 = op_a[7:4];          h6 = op_a[3:0];
                h5 = op_b[7:4];          h4 = op_b[3:0];
                h3 = mult_prod_r[15:12]; h2 = mult_prod_r[11:8];
                h1 = mult_prod_r[7:4];   h0 = mult_prod_r[3:0];
                LEDR[15:0] = mult_prod_r;
                LEDG[0]    = mult_prod_r[15];
            end

            2'b01: begin
                h7 = div_quo_r[23:20]; h6 = div_quo_r[19:16];
                h5 = div_quo_r[15:12]; h4 = div_quo_r[11:8];
                h3 = div_quo_r[7:4];   h2 = div_quo_r[3:0];
                h1 = div_lat_r[7:4];   h0 = div_lat_r[3:0];
                LEDR[17:0] = div_quo_r[23:6];
                LEDG[0]    = div_busy;
                LEDG[1]    = div_done_latched;
                LEDG[2]    = div_err_latched;
                LEDG[3]    = div_quo_r[23];
            end

            2'b10: begin
                h7 = {2'b00, mat_preset};
                h6 = mat_row;
                h5 = mat_col;
                h4 = mat_elem_sext[19:16];
                h3 = mat_elem_sext[15:12];
                h2 = mat_elem_sext[11:8];
                h1 = mat_elem_sext[7:4];
                h0 = mat_elem_sext[3:0];
                LEDR[17:0] = mat_elem;
                LEDG[0]    = mat_elem[MAT_ACCW-1];
            end

            default: begin
                h7 = mult_prod_r[15:12]; h6 = mult_prod_r[11:8];
                h5 = mult_prod_r[7:4];   h4 = mult_prod_r[3:0];
                h3 = ref_prod[15:12];    h2 = ref_prod[11:8];
                h1 = ref_prod[7:4];      h0 = ref_prod[3:0];
                LEDR[15:0] = mult_prod_r ^ ref_prod;
            end
        endcase
    end

    hex7seg u_h0 (.hex(h0), .seg(HEX0));
    hex7seg u_h1 (.hex(h1), .seg(HEX1));
    hex7seg u_h2 (.hex(h2), .seg(HEX2));
    hex7seg u_h3 (.hex(h3), .seg(HEX3));
    hex7seg u_h4 (.hex(h4), .seg(HEX4));
    hex7seg u_h5 (.hex(h5), .seg(HEX5));
    hex7seg u_h6 (.hex(h6), .seg(HEX6));
    hex7seg u_h7 (.hex(h7), .seg(HEX7));

endmodule

// Active-low 7-segment decoder for DE2-115 HEX displays
module hex7seg (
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
