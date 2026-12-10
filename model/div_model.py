"""Bit-accurate model of the Goldschmidt + Mitchell (with correction) divider (paper: arXiv 2508.14611)."""
import random, sys

def msb(x): return x.bit_length() - 1

def nocorr(u, v, WI):
    """Mitchell approx of u*v, scaled by 2^-(2WI)*... returns approx(u*v) >> WI  (== C term at scale 2^WI)."""
    if u == 0 or v == 0: return 0
    ku, kv = msb(u), msb(v)
    M = (1 << WI) - 1
    xu = (u << (WI - ku)) & M
    xv = (v << (WI - kv)) & M
    s = xu + xv
    T2 = ((1 << WI) + s) if s < (1 << WI) else (2 * s)
    return T2 >> (2 * WI - ku - kv)

def mitchell(Nv, Mv, WI, EXT):
    if Nv == 0 or Mv == 0: return 0
    kN, kM = msb(Nv), msb(Mv)
    M = (1 << WI) - 1
    xN = (Nv << (WI - kN)) & M
    xM = (Mv << (WI - kM)) & M
    s = xN + xM
    if s < (1 << WI):
        C = nocorr(xN, xM, WI)
        T = (1 << WI) + s + C
    else:
        C = nocorr((1 << WI) - xN, (1 << WI) - xM, WI)
        T = 2 * s + C
    e = kN + kM - WI - EXT
    P = (T << e) if e >= 0 else (T >> (-e))
    return P & M

def divide(N, EXT, W, a, b, iters=4):
    """a, b signed python ints in W-bit range. returns (quotient fixed-point signed int, dbz)"""
    WI = N + EXT + 2
    sign = (a < 0) ^ (b < 0)
    ua, ub = abs(a), abs(b)
    if ub == 0: return 0, 1
    p = msb(ub)
    sh = EXT - p - 1
    a0 = (ua << sh) if sh >= 0 else (ua >> (-sh))
    b0 = (ub << sh) if sh >= 0 else (ub >> (-sh))
    two = 2 << EXT
    for _ in range(iters):
        m = two - b0
        b0, a0 = mitchell(b0, m, WI, EXT), mitchell(a0, m, WI, EXT)
    mag = a0
    lim_p = (1 << (W + EXT - 1)) - 1
    lim_n = 1 << (W + EXT - 1)
    if sign: return -min(mag, lim_n), 0
    return min(mag, lim_p), 0

if __name__ == "__main__":
    random.seed(3)
    for N, EXT in ((8, 16), (16, 16), (32, 24), (64, 32), (128, 32)):
        worst = 0; worst_case = None
        for W in (8, 16, 32, 64, 128):
            if W > N: continue
            for _ in range(3000):
                a = random.randint(-(1 << (W - 1)), (1 << (W - 1)) - 1)
                b = random.randint(-(1 << (W - 1)), (1 << (W - 1)) - 1)
                if random.random() < 0.3:   # smaller magnitudes too
                    b >>= random.randint(0, W - 1)
                if b == 0 or a == 0: continue
                q, _ = divide(N, EXT, W, a, b)
                ex = a / b
                if abs(ex) >= (1 << (W - 1)) - 1: continue
                err = abs(q / (1 << EXT) - ex) / abs(ex)
                if err > worst: worst, worst_case = err, (W, a, b)
        print(N, EXT, "worst rel err %.4f" % worst, worst_case)
