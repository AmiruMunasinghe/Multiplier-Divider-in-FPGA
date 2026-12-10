"""Bit-accurate Python model of cyc4_pipelined_mult's algorithm (no HDL simulator needed)."""
import random

def rows_next(r): return 2 * (r // 3) + r % 3

def model(N, W, sgn, a, b):
    COLS = 2 * N
    M = (1 << COLS) - 1
    if W == 0:
        return 0
    def ext(v):
        s = sgn & ((v >> (W - 1)) & 1)
        return [((v >> k) & 1) if k < W else s for k in range(N)], s
    ae, sa = ext(a)
    be, _ = ext(b)
    rows = []
    for r in range(N):
        neg = sgn if r == N - 1 else 0
        row = 0
        for k in range(N):
            row |= (be[r] & (ae[k] ^ neg)) << (r + k)
        e = be[r] & (sa ^ neg)
        row |= ((~e) & 1) << (N + r)
        rows.append(row & M)
    extra = ((sgn & be[N - 1]) << (N - 1)) | (1 << N)
    rows.append(extra)
    # Wallace row reduction
    while len(rows) > 2:
        g = len(rows) // 3
        out = []
        for i in range(g):
            x, y, z = rows[3 * i:3 * i + 3]
            out.append(x ^ y ^ z)
            out.append((((x & y) | (x & z) | (y & z)) << 1) & M)
        out += rows[3 * g:]
        rows = out
    ra, rb = rows
    # Brent-Kung
    LV = (COLS - 1).bit_length()
    p0 = [((ra ^ rb) >> i) & 1 for i in range(COLS)]
    p = p0[:]
    gg = [((ra & rb) >> i) & 1 for i in range(COLS)]
    for t in range(2 * LV - 1):
        d = 1 << t if t < LV else 1 << (2 * LV - 2 - t)
        np_, ng = p[:], gg[:]
        for i in range(COLS):
            if t < LV:
                c = ((i + 1) % (2 * d)) == 0
            else:
                c = (i + 1) % (2 * d) == d and (i + 1) >= 3 * d
            if c:
                ng[i] = gg[i] | (p[i] & gg[i - d])
                np_[i] = p[i] & p[i - d]
        p, gg = np_, ng
    s = p0[0]
    for i in range(1, COLS):
        s |= (p0[i] ^ gg[i - 1]) << i
    return s & ((1 << (2 * W)) - 1)

def ref(W, sgn, a, b):
    a &= (1 << W) - 1; b &= (1 << W) - 1
    if sgn:
        if a >> (W - 1): a -= 1 << W
        if b >> (W - 1): b -= 1 << W
    return (a * b) & ((1 << (2 * W)) - 1)

random.seed(1)
bad = 0; n = 0
for N in (8, 16, 128):
    for W in ([3, 4, 5, 8] if N == 8 else [8, 16] if N == 16 else [8, 16, 32, 64, 128]):
        if W > N: continue
        m = (1 << W) - 1
        corners = [0, 1, m, m >> 1, 1 << (W - 1), m - 1]
        cases = [(x, y) for x in corners for y in corners]
        cases += [(random.getrandbits(W), random.getrandbits(W)) for _ in range(200 if N < 128 else 20)]
        for sgn in (0, 1):
            for a, b in cases:
                n += 1
                if model(N, W, sgn, a, b) != ref(W, sgn, a, b):
                    bad += 1
                    if bad < 5: print("MISMATCH", N, W, sgn, hex(a), hex(b))
print("cases", n, "mismatches", bad)
