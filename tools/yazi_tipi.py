"""Asfalt yazı tipi: yol çizgisi harflerinden esinlenen, bu oyun için çizilmiş özgün yazı tipi.

Her harf kalem çizgisi (iskelet) olarak tanımlanır; genişlik ve kalınlık parametredir. Çizgiler
yuvarlatılmış köşelerle konturlara çevrilip doğrudan TrueType dosyası olarak yazılır (ek kütüphane gerekmez).

    python tools/yazi_tipi.py            -> assets/yazi/asfalt_dar.ttf (başlık), assets/yazi/asfalt.ttf (metin)
"""
import math
import os
import struct
import sys

UPM = 1000
CAP = 700.0
DESC = -170.0
KOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "yazi")


# ---------------------------------------------------------------- geometri

def _cizgi_kesisim(p, d, q, e):
    c = d[0] * e[1] - d[1] * e[0]
    if abs(c) < 1e-9:
        return None
    t = ((q[0] - p[0]) * e[1] - (q[1] - p[1]) * e[0]) / c
    return (p[0] + d[0] * t, p[1] + d[1] * t)


def _birim(a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = math.hypot(dx, dy)
    return (dx / n, dy / n)


def _kenar(pts, radii, closed, off):
    """Yolun bir yanındaki paralel çizgi. off > 0 sol yan. Köşeler aynı merkezli yaylarla döner."""
    n = len(pts)
    out = []
    for i in range(n):
        p = pts[i]
        if not closed and i in (0, n - 1):
            d = _birim(pts[0], pts[1]) if i == 0 else _birim(pts[-2], pts[-1])
            out.append((p[0] - d[1] * off, p[1] + d[0] * off))
            continue
        a, b = pts[i - 1], pts[(i + 1) % n]
        d0, d1 = _birim(a, p), _birim(p, b)
        q0 = (p[0] - d0[1] * off, p[1] + d0[0] * off)
        q1 = (p[0] - d1[1] * off, p[1] + d1[0] * off)
        m = _cizgi_kesisim(q0, d0, q1, d1)
        if m is None:
            out.append(q0)
            continue
        cross = d0[0] * d1[1] - d0[1] * d1[0]
        r = radii[i] - off * (1.0 if cross > 0 else -1.0)  # sola dönüşte sol yan içtedir
        if radii[i] <= 0.0 or r <= 1.0:
            out.append(m)
            continue
        ang = math.atan2(cross, d0[0] * d1[0] + d0[1] * d1[1])
        t = r * math.tan(abs(ang) * 0.5)
        s = (m[0] - d0[0] * t, m[1] - d0[1] * t)
        sg = 1.0 if ang > 0 else -1.0
        c = (s[0] - d0[1] * r * sg, s[1] + d0[0] * r * sg)
        a0 = math.atan2(s[1] - c[1], s[0] - c[0])
        k = max(3, int(abs(ang) / (math.pi * 0.5) * 9))
        for j in range(k + 1):
            aa = a0 + ang * j / k
            out.append((c[0] + math.cos(aa) * r, c[1] + math.sin(aa) * r))
    return out


def _alan(p):
    return 0.5 * sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p)))


def _kirp(poly, y, ust):
    """Çokgeni yatay çizgide keser: ust True ise y'nin üstü atılır."""
    out = []
    ic = (lambda p: p[1] <= y + 1e-6) if ust else (lambda p: p[1] >= y - 1e-6)
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        if ic(a):
            out.append(a)
        if ic(a) != ic(b):
            t = (y - a[1]) / (b[1] - a[1])
            out.append((a[0] + (b[0] - a[0]) * t, y))
    return out


class Kalem:
    """Bir harfin konturları. Dış kontur saat yönünde (TrueType)."""

    def __init__(self, st, r):
        self.st = st
        self.r = r
        self.kontur = []

    def yol(self, pts, closed=False, r=None, st=None, clip=None):
        st = st or self.st
        base = self.r if r is None else r
        p = [(float(q[0]), float(q[1])) for q in pts]
        rad = [float(q[2]) if len(q) > 2 else base for q in pts]
        n = len(p)
        for i in range(n):  # kısa kenarda köşe yarıçapını küçült
            if not closed and i in (0, n - 1):
                continue
            l0 = math.dist(p[i - 1], p[i]) * (1.0 if not closed and i == 1 else 0.5)
            l1 = math.dist(p[i], p[(i + 1) % n]) * (1.0 if not closed and i == n - 2 else 0.5)
            d0, d1 = _birim(p[i - 1], p[i]), _birim(p[i], p[(i + 1) % n])
            ang = abs(math.atan2(d0[0] * d1[1] - d0[1] * d1[0], d0[0] * d1[0] + d0[1] * d1[1]))
            if ang > 1e-3:
                rad[i] = min(rad[i], min(l0, l1) / math.tan(ang * 0.5))
        sol = _kenar(p, rad, closed, st * 0.5)
        sag = _kenar(p, rad, closed, -st * 0.5)
        if closed:
            dis, ic = (sol, sag) if abs(_alan(sol)) > abs(_alan(sag)) else (sag, sol)
            self._ekle(dis, True)
            self._ekle(ic, False)
        else:
            poly = sol + sag[::-1]
            if clip:
                poly = _kirp(_kirp(poly, clip[0], False), clip[1], True)
            self._ekle(poly, True)
        return self

    def kutu(self, x, y, w, h):
        self._ekle([(x, y), (x, y + h), (x + w, y + h), (x + w, y)], True)
        return self

    def nokta(self, x, y, s=None):
        s = s or self.st * 1.08
        return self.kutu(x - s * 0.5, y - s * 0.5, s, s)

    def _ekle(self, poly, saat):
        q = []
        for a in poly:
            t = (round(a[0]), round(a[1]))
            if not q or q[-1] != t:
                q.append(t)
        if len(q) > 1 and q[0] == q[-1]:
            q.pop()
        if len(q) < 3:
            return
        if (_alan(q) < 0) != saat:
            q.reverse()
        self.kontur.append(q)


# ---------------------------------------------------------------- harfler

def harfler(st, w, sb, ince):
    """st: kalınlık, w: büyük harf iskelet genişliği, sb: yan boşluk, ince: çapraz çizgi kalınlığı.
    Dönen: {harf: (kalem, ilerleme)}"""
    G = {}
    h = st * 0.5
    T, B = CAP - h, h
    M = CAP * 0.515
    X = 520.0            # küçük harf yüksekliği
    XT = X - h
    XM = X * 0.53
    AT = CAP + 20.0      # küçük harf çıkıntısı
    D = DESC + h
    R = min(w * 0.5, st * 1.25)
    lw = w * 0.93        # küçük harf iskelet genişliği
    uc = max(st * 0.95, 95.0)  # C, S gibi harflerin kıvrılan ucu
    tam = (0.0, CAP)
    kx = (0.0, X)

    def ek(ch, genislik, *cizim, r=None, sol=None, sag=None):
        """genislik: iskelet genişliği. cizim: fonksiyonlar (kalem -> None)."""
        k = Kalem(st, R if r is None else r)
        for f in cizim:
            f(k)
        ls = (sb if sol is None else sol) + h
        rs = (sb if sag is None else sag) + h
        for c in k.kontur:
            for i, p in enumerate(c):
                c[i] = (round(p[0] + ls), p[1])
        G[ch] = (k, round(genislik + ls + rs))

    def y(*pts, **kw):
        return lambda k: k.yol(list(pts), **kw)

    def cap(*pts, yy=tam, uz=(1.0, 1.0)):
        """Çapraz çizgi: uçları yatay kesilsin diye uzatılıp kırpılır. uz: uçların uzama payı."""
        a, b = pts
        d = _birim(a, b)
        e, f = st * uz[0], st * uz[1]
        return lambda k: k.yol([(a[0] - d[0] * e, a[1] - d[1] * e), (b[0] + d[0] * f, b[1] + d[1] * f)], st=ince, clip=yy)

    def nk(x, yv, s=None):
        return lambda k: k.nokta(x, yv, s)

    dar = sb * 0.35
    # --- büyük
    aw = w * 1.1
    tepe = st * 0.30
    A = [cap((-h * 0.35, 0), (aw * 0.5 - tepe, CAP)), cap((aw + h * 0.35, 0), (aw * 0.5 + tepe, CAP)),
         lambda k: k.kutu(aw * 0.5 - tepe - st * 0.45, CAP - st * 0.8, tepe * 2 + st * 0.9, st * 0.8),
         y((aw * 0.17, CAP * 0.25), (aw * 0.83, CAP * 0.25), st=st * 0.88)]
    ek("A", aw, *A, sol=dar, sag=dar)
    ek("B", w, y((0, B, 0), (0, T, 0), (w * 0.93, T), (w * 0.93, M), (0, M, 0)), y((0, M, 0), (w, M), (w, B), (0, B, 0)), y((0, 0), (0, CAP)))
    C = [y((w, T - uc), (w, T), (0, T), (0, B), (w, B), (w, B + uc))]
    ek("C", w, *C, sag=sb * 0.75)
    ek("D", w, y((0, T, 0), (w, T), (w, B), (0, B, 0), closed=True))
    ek("E", w * 0.84, y((w * 0.84 + h, T), (0, T, 0), (0, B, 0), (w * 0.84 + h, B)), y((0, M), (w * 0.74 + h, M)), sag=dar)
    ek("F", w * 0.8, y((w * 0.8 + h, T), (0, T, 0), (0, 0)), y((0, M - 12), (w * 0.7 + h, M - 12)), sag=dar * 0.6)
    Gg = [y((w, T - uc), (w, T), (0, T), (0, B), (w, B), (w, CAP * 0.44, 0), (w * 0.5, CAP * 0.44))]
    ek("G", w, *Gg)
    ek("H", w, y((0, 0), (0, CAP)), y((w, 0), (w, CAP)), y((0, M), (w, M)))
    ek("I", 0, y((0, 0), (0, CAP)))
    ek("J", w * 0.78, y((w * 0.78, CAP), (w * 0.78, B), (0, B), (0, B + uc)), sol=dar)
    ek("K", w, y((0, 0), (0, CAP)), cap((st * 0.42, CAP * 0.33 + st * 0.75), (w, CAP), uz=(0, 1)), cap((w * 0.42, CAP * 0.56), (w + h * 0.3, 0), uz=(0, 1)), sag=dar * 0.5)
    ek("L", w * 0.78, y((0, CAP), (0, B, 0), (w * 0.78 + h, B)), sag=dar * 0.6)
    mw = w * 1.36
    ek("M", mw, y((0, 0), (0, CAP)), y((mw, 0), (mw, CAP)), cap((0, CAP), (mw * 0.5, CAP * 0.2), yy=(CAP * 0.2, CAP)), cap((mw, CAP), (mw * 0.5, CAP * 0.2), yy=(CAP * 0.2, CAP)))
    ek("N", w * 1.06, y((0, 0), (0, CAP)), y((w * 1.06, 0), (w * 1.06, CAP)), cap((0, CAP), (w * 1.06, 0)))
    O = [y((0, B), (0, T), (w, T), (w, B), closed=True)]
    ek("O", w, *O)
    ek("P", w, y((0, 0), (0, T, 0), (w, T), (w, CAP * 0.42), (0, CAP * 0.42)), sag=dar)
    ek("Q", w, *O, cap((w * 0.55, CAP * 0.24), (w + h * 0.8, -40), yy=(-40, CAP)))
    ek("R", w, y((0, 0), (0, T, 0), (w, T), (w, CAP * 0.44), (0, CAP * 0.44)), cap((w * 0.42, CAP * 0.42), (w + h * 0.3, 0)), sag=dar)
    S = [y((w, T - uc * 0.9), (w, T), (0, T), (0, M), (w, M), (w, B), (0, B), (0, B + uc * 0.9))]
    ek("S", w, *S, sol=sb * 0.8, sag=sb * 0.8)
    ek("T", w * 0.92, y((-h, T), (w * 0.92 + h, T)), y((w * 0.46, 0), (w * 0.46, T)), sol=dar, sag=dar)
    U = [y((0, CAP), (0, B), (w, B), (w, CAP))]
    ek("U", w, *U)
    ek("V", aw, cap((-h * 0.35, CAP), (aw * 0.5 - tepe * 0.4, 0)), cap((aw + h * 0.35, CAP), (aw * 0.5 + tepe * 0.4, 0)), sol=dar, sag=dar)
    vw = w * 1.62
    ek("W", vw, cap((-h * 0.2, CAP), (vw * 0.26, 0)), cap((vw * 0.5, CAP), (vw * 0.26, 0)), cap((vw * 0.5, CAP), (vw * 0.74, 0)), cap((vw + h * 0.2, CAP), (vw * 0.74, 0)), sol=dar, sag=dar)
    ek("X", w * 1.02, cap((0, 0), (w * 1.02, CAP)), cap((0, CAP), (w * 1.02, 0)), sol=dar, sag=dar)
    ek("Y", w * 1.04, cap((0, CAP), (w * 0.52, CAP * 0.42), uz=(1, 0)), cap((w * 1.04, CAP), (w * 0.52, CAP * 0.42), uz=(1, 0)), y((w * 0.52, 0), (w * 0.52, CAP * 0.45)), sol=dar, sag=dar)
    ek("Z", w * 0.94, y((-h, T), (w * 0.94 + h, T)), y((-h, B), (w * 0.94 + h, B)), cap((0, 0), (w * 0.94, CAP)), sol=sb * 0.7, sag=sb * 0.7)
    # --- Türkçe ekler
    ust = CAP + st * 0.42 + h * 1.0

    def breve(cx, y0, g):
        return y((cx - g, y0 + st * 0.62), (cx - g, y0), (cx + g, y0), (cx + g, y0 + st * 0.62), st=st * 0.72)

    def sedil(cx):
        return y((cx + st * 0.05, B), (cx + st * 0.05, -st * 1.0), (cx - st * 0.75, -st * 1.0), st=st * 0.7)

    def ikinokta(cx, yv, g):
        return [nk(cx - g, yv, st * 0.94), nk(cx + g, yv, st * 0.94)]

    def sapka(cx, y0):
        g = st * 1.0
        return [cap((cx - g, y0 - st * 0.2), (cx, y0 + st * 0.75), yy=(y0 - st * 0.2, y0 + st * 0.75)),
                cap((cx + g, y0 - st * 0.2), (cx, y0 + st * 0.75), yy=(y0 - st * 0.2, y0 + st * 0.75))]

    ek("Ç", w, *C, sedil(w * 0.5), sag=sb * 0.75)
    ek("Ş", w, *S, sedil(w * 0.5), sol=sb * 0.8, sag=sb * 0.8)
    ek("Ğ", w, *Gg, breve(w * 0.5, CAP + st * 0.72, st * 0.95))
    ek("İ", 0, y((0, 0), (0, CAP)), nk(0, CAP + st * 0.98))
    ek("Ö", w, *O, *ikinokta(w * 0.5, CAP + st * 0.92, st * 0.92))
    ek("Ü", w, *U, *ikinokta(w * 0.5, CAP + st * 0.92, st * 0.92))
    ek("Â", aw, *A, *sapka(aw * 0.5, CAP + st * 0.55), sol=dar, sag=dar)
    ek("Î", 0, y((0, 0), (0, CAP)), *sapka(0, CAP + st * 0.55), sol=sb + h * 0.6, sag=sb + h * 0.6)
    ek("Û", w, *U, *sapka(w * 0.5, CAP + st * 0.55))

    # --- küçük
    l = lw
    a_ = [y((l * 0.04, XT - uc * 0.55), (l * 0.04, XT), (l, XT), (l, 0)), y((l, XM + h * 0.1, 0), (0, XM + h * 0.1), (0, B), (l, B, 0))]
    ek("a", l, *a_, sol=sb * 0.85)
    ek("b", l, y((0, 0), (0, AT)), y((0, XT, 0), (l, XT), (l, B), (0, B, 0), closed=True))
    c_ = [y((l * 0.94, XT - uc * 0.75), (l * 0.94, XT), (0, XT), (0, B), (l * 0.94, B), (l * 0.94, B + uc * 0.75))]
    ek("c", l * 0.94, *c_, sag=sb * 0.6)
    ek("d", l, y((l, 0), (l, AT)), y((l, XT, 0), (0, XT), (0, B), (l, B, 0), closed=True))
    ek("e", l, y((0, XM - h * 0.1), (l, XM - h * 0.1, 0), (l, XT), (0, XT), (0, B), (l, B), (l, B + uc * 0.5)), sag=sb * 0.8)
    ek("f", l * 0.62, y((l * 0.22, 0), (l * 0.22, AT - h), (l * 0.62 + h * 0.6, AT - h)), y((-h * 0.7, XT), (l * 0.62 + h * 0.4, XT)), sol=dar, sag=dar * 0.4)
    g_ = [y((l, XT, 0), (0, XT), (0, B), (l, B, 0), closed=True), y((l, X), (l, D), (0, D), (0, D + uc * 0.35))]
    ek("g", l, *g_)
    ek("h", l, y((0, 0), (0, AT)), y((0, XT, 0), (l, XT), (l, 0)))
    ek("ı", 0, y((0, 0), (0, X)))
    ek("i", 0, y((0, 0), (0, X)), nk(0, X + st * 1.08))
    ek("î", 0, y((0, 0), (0, X)), *sapka(0, X + st * 0.6), sol=sb + h * 0.5, sag=sb + h * 0.5)
    ek("j", 0, y((0, X), (0, D), (-st * 1.3, D)), nk(0, X + st * 1.08))
    ek("k", l * 0.96, y((0, 0), (0, AT)), cap((st * 0.42, X * 0.3 + st * 0.5), (l * 0.9, X), yy=kx, uz=(0, 1)), cap((l * 0.3, X * 0.52), (l * 0.96 + h * 0.2, 0), yy=kx), sag=dar * 0.5)
    ek("l", st * 0.75, y((0, AT), (0, B), (st * 0.75 + h * 0.5, B)), sag=sb * 0.35)
    m2 = l * 0.86
    ek("m", m2 * 2, y((0, 0), (0, X)), y((0, XT, 0), (m2, XT), (m2, 0)), y((m2, XT, 0), (m2 * 2, XT), (m2 * 2, 0)))
    ek("n", l, y((0, 0), (0, X)), y((0, XT, 0), (l, XT), (l, 0)))
    o_ = [y((0, B), (0, XT), (l, XT), (l, B), closed=True)]
    ek("o", l, *o_, sol=sb * 0.9, sag=sb * 0.9)
    ek("p", l, y((0, DESC), (0, X)), y((0, XT, 0), (l, XT), (l, B), (0, B, 0), closed=True))
    ek("q", l, y((l, DESC), (l, X)), y((l, XT, 0), (0, XT), (0, B), (l, B, 0), closed=True))
    ek("r", l * 0.62, y((0, 0), (0, X)), y((0, XT, 0), (l * 0.62, XT), (l * 0.62, XT - uc * 0.45)), sag=dar * 0.5)
    sw = l * 0.92
    s_ = [y((sw, XT - uc * 0.4), (sw, XT), (0, XT), (0, X * 0.5), (sw, X * 0.5), (sw, B), (0, B), (0, B + uc * 0.4))]
    ek("s", sw, *s_, sol=sb * 0.75, sag=sb * 0.75)
    ek("t", l * 0.66, y((l * 0.2, X + 130), (l * 0.2, B), (l * 0.66 + h * 0.3, B)), y((-h * 0.8, XT), (l * 0.66 + h * 0.3, XT)), sol=dar, sag=dar)
    u_ = [y((0, X), (0, B), (l, B), (l, X)), y((l, 0), (l, X))]
    ek("u", l, *u_)
    ek("v", l * 1.04, cap((0, X), (l * 0.52, 0), yy=kx), cap((l * 1.04, X), (l * 0.52, 0), yy=kx), sol=dar, sag=dar)
    v2 = l * 1.6
    ek("w", v2, cap((0, X), (v2 * 0.26, 0), yy=kx), cap((v2 * 0.5, X), (v2 * 0.26, 0), yy=kx), cap((v2 * 0.5, X), (v2 * 0.74, 0), yy=kx), cap((v2, X), (v2 * 0.74, 0), yy=kx), sol=dar, sag=dar)
    ek("x", l, cap((0, 0), (l, X), yy=kx), cap((0, X), (l, 0), yy=kx), sol=dar, sag=dar)
    egim = (l * 0.52) / X
    ek("y", l * 1.04, cap((0, X), (l * 0.52, 0), yy=(st * 0.1, X)), cap((l * 1.04, X), (l * 0.52 + egim * DESC, DESC), yy=(DESC, X)), sol=dar, sag=dar)
    ek("z", l * 0.9, y((-h * 0.8, XT), (l * 0.9 + h * 0.8, XT)), y((-h * 0.8, B), (l * 0.9 + h * 0.8, B)), cap((0, 0), (l * 0.9, X), yy=kx), sol=sb * 0.6, sag=sb * 0.6)
    ek("ç", l * 0.94, *c_, sedil(l * 0.47), sag=sb * 0.6)
    ek("ş", sw, *s_, sedil(sw * 0.5), sol=sb * 0.75, sag=sb * 0.75)
    ek("ğ", l, *g_, breve(l * 0.5, X + st * 0.78, st * 0.95))
    ek("ö", l, *o_, *ikinokta(l * 0.5, X + st * 1.0, st * 0.92), sol=sb * 0.9, sag=sb * 0.9)
    ek("ü", l, *u_, *ikinokta(l * 0.5, X + st * 1.0, st * 0.92))
    ek("â", l, *a_, *sapka(l * 0.5, X + st * 0.6), sol=sb * 0.85)
    ek("û", l, *u_, *sapka(l * 0.5, X + st * 0.6))
    ek("é", l, y((0, XM - h * 0.1), (l, XM - h * 0.1, 0), (l, XT), (0, XT), (0, B), (l, B), (l, B + uc * 0.5)), y((l * 0.4, X + st * 0.6), (l * 0.75, X + st * 1.7), st=st * 0.8), sag=sb * 0.8)

    # --- rakamlar (hepsi aynı genişlikte: sayaçlar titremesin)
    d = w * 0.98
    ek("0", d, y((0, B), (0, T), (d, T), (d, B), closed=True))
    ek("1", d, y((d * 0.58, 0), (d * 0.58, CAP)), cap((d * 0.58, CAP), (d * 0.0, CAP * 0.74), yy=(CAP * 0.66, CAP)))
    ek("2", d, y((0, T - uc), (0, T), (d, T), (d, CAP * 0.5), (0, B + st * 0.4, st * 0.4), (0, B, 0), (d + h, B)))
    ek("3", d, y((0, T - uc * 0.85), (0, T), (d, T), (d, M), (d * 0.32, M)), y((d * 0.32, M), (d, M), (d, B), (0, B), (0, B + uc * 0.85)))
    ek("4", d, y((d * 0.74, 0), (d * 0.74, CAP * 0.62)), y((-h, CAP * 0.23), (d + h * 1.2, CAP * 0.23)), cap((d * 0.02, CAP * 0.23), (d * 0.6, CAP), yy=(CAP * 0.23 - h, CAP)))
    ek("5", d, y((d + h * 0.4, T), (0, T, 0), (0, CAP * 0.56, 0), (d, CAP * 0.56), (d, B), (0, B), (0, B + uc * 0.8)))
    ek("6", d, y((d, T - uc * 0.8), (d, T), (0, T), (0, B), (d, B), (d, CAP * 0.56), (0, CAP * 0.56, 0)))
    ek("7", d, y((-h, T), (d, T)), cap((d * 0.26, 0), (d * 0.96, CAP)))
    ek("8", d, y((d * 0.05, M), (d * 0.05, T), (d * 0.95, T), (d * 0.95, M), closed=True), y((0, B), (0, M), (d, M), (d, B), closed=True))
    ek("9", d, y((0, B + uc * 0.8), (0, B), (d, B), (d, T), (0, T), (0, CAP * 0.44), (d, CAP * 0.44, 0)))

    # --- işaretler
    ek(" ", 0, sol=w * 0.28, sag=w * 0.28 - st * 0.5)
    ek(".", 0, nk(0, st * 0.54), sol=sb * 0.8, sag=sb * 0.8)
    ek(",", 0, nk(0, st * 0.54), y((st * 0.1, st * 0.3), (-st * 0.35, -st * 0.95), st=st * 0.7), sol=sb * 0.8, sag=sb * 0.8)
    ek(":", 0, nk(0, st * 0.54 + 20), nk(0, X - st * 0.54), sol=sb * 0.9, sag=sb * 0.9)
    ek(";", 0, nk(0, st * 0.54), nk(0, X - st * 0.54), y((st * 0.1, st * 0.3), (-st * 0.35, -st * 0.95), st=st * 0.7), sol=sb * 0.9, sag=sb * 0.9)
    ek("·", 0, nk(0, CAP * 0.4), sol=sb * 0.9, sag=sb * 0.9)
    ek("•", 0, nk(0, CAP * 0.4, st * 1.5), sol=sb * 1.2, sag=sb * 1.2)
    ek("!", 0, y((0, CAP * 0.3), (0, CAP)), nk(0, st * 0.54))
    ek("?", w * 0.9, y((0, T - uc * 0.8), (0, T), (w * 0.9, T), (w * 0.9, CAP * 0.5), (w * 0.42, CAP * 0.5), (w * 0.42, CAP * 0.27)), nk(w * 0.42, st * 0.54), sol=sb * 0.7, sag=sb * 0.7)
    tw = w * 0.62
    ek("-", tw, y((-h * 0.6, CAP * 0.4), (tw + h * 0.6, CAP * 0.4)), sol=sb * 0.7, sag=sb * 0.7)
    ek("–", w, y((-h, CAP * 0.4), (w + h, CAP * 0.4)), sol=sb * 0.5, sag=sb * 0.5)
    ek("—", w * 1.6, y((-h, CAP * 0.4), (w * 1.6 + h, CAP * 0.4)), sol=sb * 0.5, sag=sb * 0.5)
    ek("_", w, y((-h, -h), (w + h, -h)), sol=0, sag=0)
    pw = w * 0.92
    ek("+", pw, y((-h * 0.4, CAP * 0.4), (pw + h * 0.4, CAP * 0.4)), y((pw * 0.5, CAP * 0.4 - pw * 0.5 - h * 0.4), (pw * 0.5, CAP * 0.4 + pw * 0.5 + h * 0.4)), sol=sb * 0.7, sag=sb * 0.7)
    ek("=", pw, y((-h * 0.4, CAP * 0.28), (pw + h * 0.4, CAP * 0.28)), y((-h * 0.4, CAP * 0.54), (pw + h * 0.4, CAP * 0.54)), sol=sb * 0.7, sag=sb * 0.7)
    ek("×", pw * 0.8, cap((0, 90), (pw * 0.8, 90 + pw * 0.95), yy=(90, 90 + pw * 0.95)), cap((0, 90 + pw * 0.95), (pw * 0.8, 90), yy=(90, 90 + pw * 0.95)), sol=sb * 0.6, sag=sb * 0.6)
    ek("*", pw * 0.6, y((pw * 0.3, CAP * 0.62), (pw * 0.3, CAP)), y((0, CAP * 0.72), (pw * 0.6, CAP * 0.9), st=st * 0.8), y((0, CAP * 0.9), (pw * 0.6, CAP * 0.72), st=st * 0.8), sol=sb * 0.6, sag=sb * 0.6)
    ek("/", w * 0.7, cap((0, -40), (w * 0.7, CAP + 40), yy=(-40, CAP + 40)), sol=dar, sag=dar)
    ek("|", 0, y((0, -80), (0, CAP + 60)), sol=sb, sag=sb)
    pr = w * 0.42
    ek("(", pr, y((pr + h * 0.5, CAP + 50), (0, CAP + 50, pr), (0, -90, pr), (pr + h * 0.5, -90)), sag=dar)
    ek(")", pr, y((-h * 0.5, CAP + 50), (pr, CAP + 50, pr), (pr, -90, pr), (-h * 0.5, -90)), sol=dar)
    ek("[", pr, y((pr + h * 0.3, CAP + 50), (0, CAP + 50, 0), (0, -90, 0), (pr + h * 0.3, -90)), sag=dar)
    ek("]", pr, y((-h * 0.3, CAP + 50), (pr, CAP + 50, 0), (pr, -90, 0), (-h * 0.3, -90)), sol=dar)
    for q in "'’‘":
        ek(q, 0, y((0, CAP * 0.72), (0, CAP + 10)), sol=sb * 0.6, sag=sb * 0.6)
    for q in "\"“”":
        ek(q, st * 1.7, y((0, CAP * 0.72), (0, CAP + 10)), y((st * 1.7, CAP * 0.72), (st * 1.7, CAP + 10)), sol=sb * 0.6, sag=sb * 0.6)
    ek("$", d, *[y((d, T - uc * 0.75), (d, T), (0, T), (0, M), (d, M), (d, B), (0, B), (0, B + uc * 0.75))],
       y((d * 0.5, T), (d * 0.5, CAP + st * 0.8), st=st * 0.85), y((d * 0.5, B), (d * 0.5, -st * 0.8), st=st * 0.85))
    zz = w * 0.5
    k_ = st * 0.74
    kh = k_ * 0.5
    pc = zz * 2 + st * 1.25
    ek("%", pc, y((0, CAP * 0.55), (0, CAP - kh), (zz, CAP - kh), (zz, CAP * 0.55), closed=True, st=k_),
       y((pc - zz, kh), (pc - zz, CAP * 0.45), (pc, CAP * 0.45), (pc, kh), closed=True, st=k_), cap((pc * 0.24, 0), (pc * 0.76, CAP)))
    ek("&", w * 1.05, y((w * 1.1, 40), (w * 0.12, CAP * 0.72, st), (w * 0.12, T), (w * 0.75, T), (w * 0.75, CAP * 0.6), (0, CAP * 0.34), (0, B), (w * 0.95, B), (w * 0.95, CAP * 0.38)))
    ek("#", w, y((w * 0.25, 0), (w * 0.25, CAP), st=st * 0.8), y((w * 0.78, 0), (w * 0.78, CAP), st=st * 0.8), y((-h * 0.6, CAP * 0.32), (w + h * 0.6, CAP * 0.32), st=st * 0.8), y((-h * 0.6, CAP * 0.68), (w + h * 0.6, CAP * 0.68), st=st * 0.8), sol=dar, sag=dar)
    ek("°", w * 0.42, y((0, CAP * 0.72), (0, CAP - h * 0.4), (w * 0.42, CAP - h * 0.4), (w * 0.42, CAP * 0.72), closed=True, st=st * 0.7), sol=sb * 0.6, sag=sb * 0.6)

    def ok(cx, cy, g, yon):  # köşeli ok başı
        a, b = (cx - yon * g * 0.55, cy + g), (cx - yon * g * 0.55, cy - g)
        return y(a, (cx + yon * g * 0.45, cy, 0), b, st=st * 0.86)
    ek("→", w * 1.3, y((-h, CAP * 0.4), (w * 1.2, CAP * 0.4), st=st * 0.86), ok(w * 1.08, CAP * 0.4, w * 0.36 + st * 0.6, 1))
    ek("←", w * 1.3, y((w * 0.1, CAP * 0.4), (w * 1.3 + h, CAP * 0.4), st=st * 0.86), ok(w * 0.22, CAP * 0.4, w * 0.36 + st * 0.6, -1))
    ek("»", w * 0.7 + st, ok(w * 0.26, X * 0.5, w * 0.4 + st * 0.3, 1), ok(w * 0.5 + st * 1.1, X * 0.5, w * 0.4 + st * 0.3, 1), sol=dar)
    ek("«", w * 1.0, ok(w * 0.2, X * 0.5, w * 0.4, -1), ok(w * 0.74, X * 0.5, w * 0.4, -1), sag=dar)
    ek(">", w * 0.7, ok(w * 0.38, CAP * 0.4, w * 0.5, 1))
    ek("<", w * 0.7, ok(w * 0.32, CAP * 0.4, w * 0.5, -1))
    ek("✓", w * 1.1, y((0, CAP * 0.38), (w * 0.36, CAP * 0.12, 0), (w * 1.1, CAP * 0.78)))
    dalga = [(0, 0), (w * 0.26, st * 0.7), (w * 0.7, -st * 0.7), (w * 0.96, 0)]
    ek("≈", w * 0.96, y(*[(a, b + CAP * 0.54) for a, b in dalga], r=st, st=st * 0.8), y(*[(a, b + CAP * 0.28) for a, b in dalga], r=st, st=st * 0.8), sol=sb * 0.7, sag=sb * 0.7)
    ek("~", w * 0.96, y(*[(a, b + CAP * 0.4) for a, b in dalga], r=st, st=st * 0.8), sol=sb * 0.7, sag=sb * 0.7)
    kk = CAP * 0.56
    ek("■", kk - st, lambda k: k.kutu(-h, CAP * 0.08, kk, kk), sol=sb * 0.5, sag=sb * 0.5)
    ek("□", kk - st, y((0, CAP * 0.08 + h), (0, CAP * 0.08 + kk - h), (kk - st, CAP * 0.08 + kk - h), (kk - st, CAP * 0.08 + h), closed=True, r=0, st=st * 0.6), sol=sb * 0.5, sag=sb * 0.5)
    ek("●", kk - st, y((0, CAP * 0.08 + h), (0, CAP * 0.08 + kk - h), (kk - st, CAP * 0.08 + kk - h), (kk - st, CAP * 0.08 + h), closed=True, r=kk),
       lambda k: k.kutu(kk * 0.5 - h - st * 0.9, CAP * 0.08 + kk * 0.5 - st * 0.9, st * 1.8, st * 1.8), sol=sb * 0.5, sag=sb * 0.5)
    ek("▶", kk - st, lambda k: k._ekle([(-h, CAP * 0.08), (-h, CAP * 0.08 + kk), (kk - h, CAP * 0.08 + kk * 0.5)], True), sol=sb * 0.5, sag=sb * 0.5)
    ek("▼", kk - st, lambda k: k._ekle([(-h, CAP * 0.08 + kk), (kk - h, CAP * 0.08 + kk), (kk * 0.5 - h, CAP * 0.08)], True), sol=sb * 0.5, sag=sb * 0.5)
    ek("…", st * 5, nk(0, st * 0.54), nk(st * 2.5, st * 0.54), nk(st * 5, st * 0.54), sol=sb * 0.8, sag=sb * 0.8)
    ek("@", w * 1.2, y((w * 0.85, CAP * 0.3), (w * 0.85, CAP * 0.66), (w * 0.35, CAP * 0.66), (w * 0.35, CAP * 0.3), (w * 1.2, CAP * 0.3), (w * 1.2, T), (0, T), (0, B), (w * 1.1, B), st=st * 0.75))
    # eksik harf kutusu
    ek(".notdef", w, y((0, B), (0, T), (w, T), (w, B), closed=True, r=0, st=st * 0.5))
    return G


# Harf aralığı düzeltmeleri (iskelet genişliğine oran)
ARALIK = {"AT": -.16, "TA": -.16, "AV": -.14, "VA": -.14, "AY": -.16, "YA": -.16, "LT": -.18, "LY": -.18, "LV": -.14,
          "FA": -.12, "PA": -.12, "TE": -.0, "Ta": -.16, "Te": -.16, "To": -.16, "Ya": -.14, "Yo": -.14, "Ve": -.08,
          "KO": -.05, "RT": -.06, "RY": -.06, "AĞ": -.04, "AÇ": -.04, "KA": .0, "ke": -.05, "ko": -.05, "ka": -.05,
          "r.": -.14, "r,": -.14, "y.": -.12, "y,": -.12, "v.": -.12, "74": -.08}


# ---------------------------------------------------------------- TrueType yazıcı

def _tablo_topla(b):
    b = b + b"\0" * (-len(b) % 4)
    return sum(struct.unpack(">%dI" % (len(b) // 4), b)) & 0xFFFFFFFF


def ttf_yaz(yol, G, ad, w, agirlik):
    adlar = [".notdef"] + sorted(k for k in G if k != ".notdef")
    kod = {ord(c): i for i, c in enumerate(adlar) if len(c) == 1}
    kod[0xA0] = kod[0x20]
    glyf, loca, hmtx = b"", [0], b""
    xmin0 = ymin0 = 10 ** 6
    xmax0 = ymax0 = -10 ** 6
    mp = mc = 0
    advmax = 0
    for c in adlar:
        k, adv = G[c]
        ks = k.kontur
        data = b""
        lsb = 0
        if ks:
            xs = [p[0] for q in ks for p in q]
            ys = [p[1] for q in ks for p in q]
            bb = (min(xs), min(ys), max(xs), max(ys))
            lsb = bb[0]
            xmin0, ymin0 = min(xmin0, bb[0]), min(ymin0, bb[1])
            xmax0, ymax0 = max(xmax0, bb[2]), max(ymax0, bb[3])
            data = struct.pack(">hhhhh", len(ks), *bb)
            n = -1
            for q in ks:
                n += len(q)
                data += struct.pack(">H", n)
            mp, mc = max(mp, n + 1), max(mc, len(ks))
            data += struct.pack(">H", 0)
            bayrak = bytearray([1] * (n + 1))
            bayrak[0] |= 0x40  # üst üste binen konturlar: çizici kenarları düzgün birleştirsin
            data += bytes(bayrak)
            px = py = 0
            dx, dy = b"", b""
            for q in ks:
                for p in q:
                    dx += struct.pack(">h", p[0] - px)
                    dy += struct.pack(">h", p[1] - py)
                    px, py = p
            data += dx + dy
            data += b"\0" * (-len(data) % 4)
        glyf += data
        loca.append(len(glyf))
        advmax = max(advmax, adv)
        hmtx += struct.pack(">Hh", adv, lsb)
    ng = len(adlar)
    asc, dsc = 960, -260
    # cmap biçim 4
    seg = []
    for cp in sorted(kod):
        if seg and cp == seg[-1][1] + 1 and kod[cp] - cp == seg[-1][2]:
            seg[-1][1] = cp
        else:
            seg.append([cp, cp, kod[cp] - cp])
    seg.append([0xFFFF, 0xFFFF, 1])
    sc = len(seg)
    es = int(math.log2(sc))
    sr = 2 * 2 ** es
    sub = struct.pack(">HHHH", sc * 2, sr, es, sc * 2 - sr)
    sub += b"".join(struct.pack(">H", s[1]) for s in seg) + b"\0\0"
    sub += b"".join(struct.pack(">H", s[0]) for s in seg)
    sub += b"".join(struct.pack(">H", s[2] & 0xFFFF) for s in seg) + b"\0\0" * sc
    sub = struct.pack(">HHH", 4, len(sub) + 6, 0) + sub
    cmap = struct.pack(">HHHHI", 0, 1, 3, 1, 12) + sub
    # kern
    cift = sorted((kod[ord(a[0])], kod[ord(a[1])], round(v * w)) for a, v in ARALIK.items() if v and ord(a[0]) in kod and ord(a[1]) in kod)
    e2 = int(math.log2(len(cift)))
    kern = struct.pack(">HHHHHHHHH", 0, 1, 0, 14 + 6 * len(cift), 1, len(cift), 6 * 2 ** e2, e2, 6 * (len(cift) - 2 ** e2))
    kern += b"".join(struct.pack(">HHh", *c) for c in cift)
    head = struct.pack(">IIIIHHqqhhhhHHhhh", 0x10000, 0x10000, 0, 0x5F0F3CF5, 3, UPM, 3848688000, 3848688000,
                       xmin0, ymin0, xmax0, ymax0, 0, 8, 2, 1, 0)
    hhea = struct.pack(">IhhhHhhhhhhhhhhhH", 0x10000, asc, dsc, 0, advmax, 0, 0, xmax0, 1, 0, 0, 0, 0, 0, 0, 0, ng)
    maxp = struct.pack(">IHHHHHHHHHHHHHH", 0x10000, ng, mp, mc, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0)
    os2 = struct.pack(">HhHHHhhhhhhhhhhh10sIIII4sHHHhhhHHIIhhHHH", 4, round(advmax / 2), agirlik, 4, 0, 650, 600, 0, 75, 650, 600, 0, 350, 50, 250, 0,
                      b"\0" * 10, 7, 0, 0, 0, b"ASFL", 0x40, min(kod), 0xFFFF, asc, dsc, 0, asc, -dsc, 1 | 1 << 4, 0, 520, 700, 0, 32, 2)
    kayit = [(1, ad), (2, "Regular"), (3, ad + " 1"), (4, ad), (5, "Version 1.0"), (6, ad.replace(" ", "")), (0, "Asfalt Kacagi icin cizildi")]
    metin, rec = b"", b""
    for nid, s in sorted(kayit):
        b = s.encode("utf-16-be")
        rec += struct.pack(">HHHHHH", 3, 1, 0x409, nid, len(b), len(metin))
        metin += b
    name = struct.pack(">HHH", 0, len(kayit), 6 + len(rec)) + rec + metin
    post = struct.pack(">IIhhIIIII", 0x30000, 0, -100, 60, 0, 0, 0, 0, 0)
    T = {"OS/2": os2, "cmap": cmap, "glyf": glyf, "head": head, "hhea": hhea, "hmtx": hmtx, "kern": kern,
         "loca": b"".join(struct.pack(">I", x) for x in loca), "maxp": maxp, "name": name, "post": post}
    n = len(T)
    e = int(math.log2(n))
    bas = struct.pack(">IHHHH", 0x10000, n, 16 * 2 ** e, e, 16 * (n - 2 ** e))
    ofs = 12 + 16 * n
    diz, govde = b"", b""
    hofs = 0
    for t in sorted(T):
        b = T[t]
        if t == "head":
            hofs = ofs
        diz += t.encode() + struct.pack(">III", _tablo_topla(b), ofs, len(b))
        b += b"\0" * (-len(b) % 4)
        govde += b
        ofs += len(b)
    dosya = bytearray(bas + diz + govde)
    dosya[hofs + 8:hofs + 12] = struct.pack(">I", (0xB1B0AFBA - _tablo_topla(bytes(dosya))) & 0xFFFFFFFF)
    with open(yol, "wb") as f:
        f.write(dosya)
    print("%s: %d harf, %d KB" % (os.path.basename(yol), ng, len(dosya) // 1024))


if __name__ == "__main__":
    os.makedirs(KOK, exist_ok=True)
    ttf_yaz(os.path.join(KOK, "asfalt_dar.ttf"), harfler(st=118, w=232, sb=30, ince=112), "Asfalt Dar", 232, 700)
    ttf_yaz(os.path.join(KOK, "asfalt.ttf"), harfler(st=86, w=312, sb=52, ince=82), "Asfalt", 312, 500)
