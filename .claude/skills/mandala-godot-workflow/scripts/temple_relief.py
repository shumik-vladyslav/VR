# Резьба храма: карты высот (0..1), которые temple_build.py кладёт на камень. Проверка: <python Blender> temple_relief.py <папка>
import numpy as np
N = 2048
Y, X = (np.mgrid[0:N, 0:N].astype('f4') + .5) / N
pi = np.pi
def st(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def petals_ring(h, x, y, R0, R1, n, rot, lift, width=1.0, rib=True):
    """кольцо лепестков от R0 до R1 поверх h: выпуклые, с кромкой и жилкой, остриём наружу"""
    r = np.hypot(x, y); a = np.arctan2(y, x) + rot; s = 2 * pi / n; q = np.abs((a + s / 2) % s - s / 2) / (s / 2); t = (r - R0) / (R1 - R0)
    w = np.where(t < .55, .80 + .20 * np.sin(np.clip(t, 0, .55) / .55 * pi / 2), np.sqrt(np.clip(1 - np.clip((t - .55) / .45, 0, None) ** 1.8, 0, 1))) * width; d = w - q
    m = (d > 0) & (t > 0) & (t < 1); body = lift + .16 * st(0, .55, d) * (1 - .35 * t) + .07 * (st(0, .05, d) - st(.10, .17, d))
    if rib: body = body - .05 * (1 - st(.0, .06, q)) * st(.1, .3, t) * (1 - st(.75, .95, t))
    return np.where(m, np.maximum(body * st(0, .03, d) + h * (1 - st(0, .03, d)), 0), h)
def ring(h, r, R, w, top): return np.maximum(h, top * np.sqrt(np.clip(1 - ((r - R) / w) ** 2, 0, 1)))
def bead_ring(h, x, y, R, rb, n, top):
    a = np.arctan2(y, x); s = 2 * pi / n; k = (a + s / 2) % s - s / 2; r = np.hypot(x, y); d = np.hypot(r - R, k * R) / rb
    return np.maximum(h, top * np.sqrt(np.clip(1 - d * d, 0, 1)))
def bead_row(h, u, v, n, v0, rb, top): k = ((u * n) % 1 - .5) / n; d = np.hypot(k, v - v0) / rb; return np.maximum(h, top * np.sqrt(np.clip(1 - d * d, 0, 1)))
def bar(h, v, v0, w, top): return np.maximum(h, top * st(0, .35, 1 - np.abs(v - v0) / w))
def rosette(h, cx, cy, R, n=8, lift=.35):
    x, y = X - cx, Y - cy; h = petals_ring(h, x, y, R * .15, R, n, 0, lift); h = petals_ring(h, x, y, R * .1, R * .62, n, pi / n, lift + .16); return np.maximum(h, (lift + .45) * np.sqrt(np.clip(1 - (np.hypot(x, y) / (R * .2)) ** 2, 0, 1)))
def border(h):
    e = np.minimum(np.minimum(X, 1 - X), np.minimum(Y, 1 - Y)); h = np.maximum(h, .72 * st(0, .006, e) * (1 - st(.024, .030, e))); h = np.maximum(h, .55 * st(.066, .070, e) * (1 - st(.078, .082, e)))
    for u, v in ((X, Y), (Y, X)):
        for v0 in (.048, .952): h = bead_row(h, u, v, 40, v0, .0112, .62)
    return h
def corner(h, R=.17):
    for cx, sx in ((.092, 1), (.908, -1)):
        for cy, sy in ((.092, 1), (.908, -1)):
            x, y = (X - cx) * sx, (Y - cy) * sy; r = np.hypot(X - .5, Y - .5); m = (r > .435) & (x > -.004) & (y > -.004)
            k = petals_ring(np.zeros_like(X), x, y, .02, R * 1.02, 12, 0, .22); k = petals_ring(k, x, y, .012, R * .6, 12, pi / 12, .38); h = np.where(m, np.maximum(h, k), h)
    return h
def medallion():                                    # большой лотос в четыре слоя
    x, y = X - .5, Y - .5; r = np.hypot(x, y); h = corner(border(np.full_like(X, .04))); h = np.where(r < .425, .02, h); h = ring(h, r, .415, .016, .70); h = bead_ring(h, x, y, .386, .0095, 72, .55)
    for R0, R1, n, q, l in ((.10, .370, 24, 0, .10), (.09, .300, 24, .5, .22), (.07, .225, 16, 0, .34), (.045, .150, 12, .5, .47)): h = petals_ring(h, x, y, R0, R1, n, q * 2 * pi / n, l)
    h = ring(h, r, .062, .010, .82); return np.maximum(bead_ring(h, x, y, .040, .0085, 12, .85), .95 * np.sqrt(np.clip(1 - (r / .024) ** 2, 0, 1)))
def medallion2():                                   # венок из двенадцати розеток вокруг лотоса
    x, y = X - .5, Y - .5; r = np.hypot(x, y); h = corner(border(np.full_like(X, .04))); h = np.where(r < .425, .02, h); h = ring(h, r, .415, .016, .70)
    for k in range(12): a = 2 * pi * k / 12; h = rosette(h, .5 + .325 * np.cos(a), .5 + .325 * np.sin(a), .066, 8, .16)
    for k in range(12): a = 2 * pi * (k + .5) / 12; d = np.hypot(X - .5 - .365 * np.cos(a), Y - .5 - .365 * np.sin(a)); h = np.maximum(h, .5 * np.sqrt(np.clip(1 - (d / .014) ** 2, 0, 1)))
    h = ring(h, r, .245, .009, .62); h = bead_ring(h, x, y, .226, .008, 48, .5)
    for R0, R1, n, q, l in ((.05, .210, 16, 0, .16), (.04, .150, 16, .5, .32), (.03, .095, 8, 0, .48)): h = petals_ring(h, x, y, R0, R1, n, q * 2 * pi / n, l)
    return np.maximum(h, .95 * np.sqrt(np.clip(1 - (r / .030) ** 2, 0, 1)))
def frieze(L=2.5):                                  # фриз (кусок в L раз длиннее высоты): вьющийся стебель, крупные завитки с цветами, листья, ряды бусин
    U = X * L; h = np.zeros_like(X); lam = L / 2; k = 2 * pi / lam; amp = .155; w = .5 + amp * np.sin(k * U); d = np.abs(Y - w) / np.sqrt(1 + (k * amp * np.cos(k * U)) ** 2); stem = .55 * np.sqrt(np.clip(1 - (d / .024) ** 2, 0, 1)); R = .262; q = .115
    for m in range(-1, 5):
        s = 1 if m % 2 == 0 else -1; cx = (m + .5) * lam / 2; cy = .5 - s * .045; x, y = U - cx, (Y - cy) * s; r = np.hypot(x, y); a = np.arctan2(y, x) % (2 * pi); near = r < R * 1.5
        c = np.zeros_like(X)
        for j in range(9):                          # листья снаружи и внутри завитка
            for side in (1, -1):
                b = .25 + j * .62; rr = R * np.exp(-q * b); px, py = rr * np.cos(b), rr * np.sin(b); ang = b + (-.70 if side > 0 else -2.35); ln, wd = (.105, .034) if side > 0 else (.075, .026); dx, dy = x - px, y - py; al = (dx * np.cos(ang) + dy * np.sin(ang)) / ln; ac = np.abs(-dx * np.sin(ang) + dy * np.cos(ang)) / wd
                dd = np.sin(np.clip(al, 0, 1) ** .8 * pi) ** .8 - ac; c = np.where((al > 0) & (al < 1) & (dd > 0), np.maximum(c, .20 + .24 * st(0, .6, dd) - .10 * (1 - st(0, .14, ac))), c)
        for t in range(3): rr = R * np.exp(-q * (a + 2 * pi * t)); c = np.maximum(c, (.60 - .05 * t) * np.sqrt(np.clip(1 - ((r - rr) / (.024 * (rr / R) ** .5)) ** 2, 0, 1)) * (r > .10))
        f = petals_ring(np.zeros_like(X), x, y, .02, .112, 10, 0, .26); f = petals_ring(f, x, y, .012, .070, 10, pi / 10, .42); f = np.maximum(f, .86 * np.sqrt(np.clip(1 - (r / .024) ** 2, 0, 1))); c = np.where(r < .113, np.maximum(f, 0), c); h = np.where(near, np.maximum(h, c), h)
    h = np.maximum(h, stem); h = np.where((Y < .165) | (Y > .835), 0, h)
    for v0, w_, t in ((.018, .02, .75), (.982, .02, .75), (.148, .012, .6), (.852, .012, .6)): h = bar(h, Y, v0, w_, t)
    for v0 in (.083, .917): n = 40; e = ((X * n) % 1 - .5) / n * L; h = np.maximum(h, .72 * np.sqrt(np.clip(1 - (np.hypot(e, Y - v0) / .027) ** 2, 0, 1)))
    return h
def lattice():                                      # ромбы из лент, в каждом цветок
    k = 3; u, v = (X * k + Y * k) % 1, (X * k - Y * k) % 1; e = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v)); h = .62 * np.sqrt(np.clip(1 - (e / .075) ** 2, 0, 1)) - .12 * (1 - st(0, .018, e)); h = np.maximum(h, 0)
    for ox, oy in ((.5, 0), (0, .5)):
        x, y = ((X * k + ox) % 1 - .5) / k, ((Y * k + oy) % 1 - .5) / k; c = petals_ring(np.zeros_like(X), x, y, .012, .098, 8, pi / 8, .10); c = petals_ring(c, x, y, .008, .062, 8, 0, .24); c = np.maximum(c, .6 * np.sqrt(np.clip(1 - (np.hypot(x, y) / .017) ** 2, 0, 1))); h = np.where(e > .085, np.maximum(h, c), h)
    return h
def petals():                                       # ряд лепестков лотоса в два слоя
    h = np.zeros_like(X)
    for off, top, lift in ((.5, .90, .05), (0, .80, .28)):
        q = np.abs((X * 8 + off) % 1 - .5) * 2; t = Y / top; w = np.where(t < .5, .97, np.sqrt(np.clip(1 - ((t - .5) / .5) ** 2, 0, 1)) * .97); d = w - q; b = lift + .34 * st(0, .6, d) + .14 * (st(0, .06, d) - st(.12, .20, d)) - .09 * (1 - st(0, .07, q)) * st(.05, .2, t) * (1 - st(.7, .9, t)); h = np.where((d > 0) & (t < 1), np.maximum(b * st(0, .05, d), h * (1 - st(0, .05, d))), h)
    return bar(h, Y, .03, .035, .8)
def jali():                                         # 1 — камень, 0 — отверстие: звёзды и кресты с фаской
    x, y = (X * 7) % 1 - .5, (Y * 7) % 1 - .5; s = np.minimum(np.maximum(abs(x), abs(y)) / .29, (abs(x) + abs(y)) / .41); x2, y2 = (X * 7 + .5) % 1 - .5, (Y * 7 + .5) % 1 - .5; m = np.minimum(s, (abs(x2) + abs(y2)) / .16)
    return st(.97, 1.02, m) * (.72 + .28 * st(1.02, 1.22, m))
ALL = dict(medallion=medallion, medallion2=medallion2, frieze=frieze, lattice=lattice, petals=petals, jali=jali)
def load(cache):                                    # готовые карты лежат рядом и пересчитываются, только если изменился этот файл
    import os
    os.makedirs(cache, exist_ok=True); me = os.path.getmtime(os.path.abspath(__file__)); out = {}
    for k, f in ALL.items():
        p = os.path.join(cache, f'relief_{k}.npy')
        if not os.path.exists(p) or os.path.getmtime(p) < me: np.save(p, np.nan_to_num(f()).astype('f4'))   # не f2: на половинной точности склоны идут ступеньками, и золото рябит
        out[k] = np.load(p).astype('f4')
    return out
if __name__ == '__main__':
    import sys, zlib, struct
    a = np.concatenate([np.concatenate([f[::-4, ::4] for f in list(load(sys.argv[1]).values())[i:i + 3]], 1) for i in (0, 3)], 0); gy, gx = np.gradient(a); s = np.clip(.45 + 6 * (-gx + -gy) + .25 * a, 0, 1); b = (s * 255).astype('u1'); h, w = b.shape; raw = np.zeros((h, w + 1), 'u1'); raw[:, 1:] = b
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d)); open(sys.argv[1] + '/relief.png', 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 0, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw.tobytes())) + ch(b'IEND', b''))
