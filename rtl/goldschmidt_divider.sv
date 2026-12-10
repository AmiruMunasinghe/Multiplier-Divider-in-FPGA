// ============================================================================
// Parameterized signed fixed-point divider: Goldschmidt iteration with
// Mitchell (+correction) multipliers.  Follows arXiv:2508.14611
// ("FPGA Design and Implementation of Fixed-Point Fast Divider Using
//  Goldschmidt Division Algorithm and Mitchell Multiplication Algorithm").
//
//  Operand width N is a COMPILE-TIME parameter (8/16/32/64/128, ...): only the
//  hardware for an N-bit divider is generated (no runtime mode muxes).
//  dividend/divisor : N-bit two's complement
//  quotient : two's complement fixed point, EXT fractional bits,
//             N integer bits (total width N+EXT)
//             quotient_real = quotient / 2^EXT   (saturates to the N-bit range)
//  Accuracy: Mitchell multipliers make the result approximate (~99%, i.e.
//            relative error < ~1%), exactly as in the paper.
//
//  Architecture (paper Fig.1): input sign converter -> normalization shifter
//  (divisor into [0.5,1)) -> 4 Goldschmidt iterations
//  (m = 2 - b ; a = m*a ; b = m*b, multipliers = Mitchell) -> output sign
//  converter, controlled by an FSM and a data register.
//
//  Handshake: pulse `start` for one cycle with valid operands in IDLE.
//             `busy` is high while computing; `done` pulses for one cycle
//             when `quotient` is valid (11 clocks after start).
//  Divide by zero -> quotient = 0 and `error` = 1.
// ============================================================================
module goldschmidt_divider #(
    parameter int N   = 64,      // operand width (compile time)
    parameter int EXT = 64       // fractional bits (paper: "extension")
) (
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 start,
    input  logic [N-1:0]         dividend,
    input  logic [N-1:0]         divisor,
    output logic                 busy,
    output logic                 done,
    output logic                 error,
    output logic [N+EXT-1:0]     quotient
);

    // Internal unsigned fixed-point word: N+2 integer bits, EXT fractional
    localparam int WI = N + EXT + 2;

    // Index of the most significant '1' (x must be non-zero)
    function automatic int msb_idx(input logic [WI:0] x);
        int r;
        r = 0;
        for (int i = 0; i <= WI; i++)
            if (x[i]) r = i;
        return r;
    endfunction

    // ------------------------------------------------------------------
    // Mitchell multiplication WITHOUT correction, used for the correction
    // term:  returns approx(u*v) >> WI   (u,v up to 2^WI, scale 2^WI)
    // ------------------------------------------------------------------
    function automatic logic [WI-1:0] mitchell_nc(
        input logic [WI:0] u,
        input logic [WI:0] v
    );
        int ku, kv, sh;
        logic [WI-1:0] xu, xv, ut, vt;
        logic [WI:0]   s;
        logic [WI+1:0] t2, res;
        if (u == '0 || v == '0) return '0;
        ku = msb_idx(u);
        kv = msb_idx(v);
        ut = u[WI-1:0];
        vt = v[WI-1:0];
        xu = ut << (WI - ku);              // mantissa fraction (leading 1 dropped)
        xv = vt << (WI - kv);
        s  = {1'b0, xu} + {1'b0, xv};
        t2 = s[WI] ? {s, 1'b0} : {2'b01, s[WI-1:0]};
        sh = 2*WI - ku - kv;
        res = t2 >> sh;
        return res[WI-1:0];
    endfunction

    // ------------------------------------------------------------------
    // Mitchell multiplier with correction (paper Fig. 7).
    // Inputs/outputs are unsigned fixed point with EXT fractional bits.
    // ------------------------------------------------------------------
    function automatic logic [WI-1:0] mitchell_mul(
        input logic [WI-1:0] nv,
        input logic [WI-1:0] mv
    );
        int kn, km, e;
        logic [WI-1:0] xn, xm, c;
        logic [WI:0]   s;
        logic [WI+1:0] t, p;
        logic [WI:0]   one;
        if (nv == '0 || mv == '0) return '0;
        kn  = msb_idx({1'b0, nv});
        km  = msb_idx({1'b0, mv});
        xn  = nv << (WI - kn);
        xm  = mv << (WI - km);
        s   = {1'b0, xn} + {1'b0, xm};
        one = {1'b1, {WI{1'b0}}};
        if (!s[WI]) begin
            // xN + xM < 1 : NM = 2^(kN+kM) * (1 + xN + xM + xN*xM)
            c = mitchell_nc({1'b0, xn}, {1'b0, xm});
            t = {2'b01, s[WI-1:0]} + {2'b00, c};
        end else begin
            // xN + xM >= 1 : NM = 2^(kN+kM) * (2(xN+xM) + (1-xN)(1-xM))
            c = mitchell_nc(one - {1'b0, xn}, one - {1'b0, xm});
            t = {s, 1'b0} + {2'b00, c};
        end
        e = kn + km - WI - EXT;
        if (e >= 0) p = t << e;
        else        p = t >> (-e);
        return p[WI-1:0];
    endfunction

    // ------------------------------------------------------------------
    // Input sign converter + normalization shifter (combinational)
    // ------------------------------------------------------------------
    logic [N-1:0]  dvd_r, dvs_r;

    logic          n_sign, n_zero;
    logic [WI-1:0] n_a0, n_b0;

    always_comb begin : norm
        int            p, sh;
        logic [N-1:0]  ua, ub;
        logic [WI-1:0] uaw, ubw;
        ua = dvd_r[N-1] ? (~dvd_r + 1'b1) : dvd_r;     // |dividend|
        ub = dvs_r[N-1] ? (~dvs_r + 1'b1) : dvs_r;     // |divisor|
        n_sign = dvd_r[N-1] ^ dvs_r[N-1];
        n_zero = (ub == '0);
        uaw = ua;
        ubw = ub;
        p = 0;
        for (int k = 0; k < N; k++)
            if (ub[k]) p = k;
        sh = EXT - p - 1;                 // b0 = b / 2^(p+1)  in [0.5, 1)
        if (sh >= 0) begin
            n_a0 = uaw << sh;
            n_b0 = ubw << sh;
        end else begin
            n_a0 = uaw >> (-sh);
            n_b0 = ubw >> (-sh);
        end
    end

    // ------------------------------------------------------------------
    // FSM + data register
    // ------------------------------------------------------------------
    typedef enum logic [2:0] {S_IDLE, S_NORM, S_COEF, S_MUL, S_OUT} state_t;
    state_t state;

    logic [WI-1:0] a_r, b_r, m_r;
    logic [1:0]    iter;
    logic          sign_r, err_r;

    // Combinational iteration unit outputs
    logic [WI-1:0] m_next, a_next, b_next;
    assign m_next = ({1'b1, {(EXT+1){1'b0}}} - b_r);     // 2.0 - b
    assign a_next = mitchell_mul(a_r, m_r);
    assign b_next = mitchell_mul(b_r, m_r);

    // Output sign converter (saturating to the W-bit range)
    logic [N+EXT-1:0] q_comb;
    always_comb begin : outconv
        logic [WI-1:0]    lim, mag;
        logic [N+EXT-1:0] mq;
        lim = '0;
        lim[N+EXT-1] = 1'b1;                      // 2^(N-1) in fixed point
        mag = a_r;
        if (sign_r) begin
            if (mag > lim) mag = lim;
        end else begin
            if (mag >= lim) mag = lim - 1'b1;
        end
        mq = mag[N+EXT-1:0];
        q_comb = sign_r ? (~mq + 1'b1) : mq;
        if (err_r) q_comb = '0;
    end

    assign busy = (state != S_IDLE);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            done     <= 1'b0;
            error    <= 1'b0;
            quotient <= '0;
            iter     <= '0;
            a_r      <= '0;
            b_r      <= '0;
            m_r      <= '0;
            sign_r   <= 1'b0;
            err_r    <= 1'b0;
            dvd_r    <= '0;
            dvs_r    <= '0;
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: begin
                    if (start) begin
                        dvd_r  <= dividend;
                        dvs_r  <= divisor;
                        state  <= S_NORM;
                    end
                end

                S_NORM: begin
                    sign_r <= n_sign;
                    err_r  <= n_zero;
                    a_r    <= n_a0;
                    b_r    <= n_b0;
                    iter   <= '0;
                    state  <= n_zero ? S_OUT : S_COEF;
                end

                S_COEF: begin               // m = 2 - b
                    m_r   <= m_next;
                    state <= S_MUL;
                end

                S_MUL: begin                // a = m*a ; b = m*b (parallel)
                    a_r <= a_next;
                    b_r <= b_next;
                    if (iter == 2'd3) begin
                        state <= S_OUT;
                    end else begin
                        iter  <= iter + 2'd1;
                        state <= S_COEF;
                    end
                end

                S_OUT: begin
                    quotient <= q_comb;
                    error    <= err_r;
                    done     <= 1'b1;
                    state    <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
