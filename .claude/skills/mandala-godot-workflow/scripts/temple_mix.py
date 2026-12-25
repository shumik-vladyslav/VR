# Собирает текстуры храма из запечённых частей (temple_build.py bake): цвет × свет в сторону нормали рельефа + свечение окон.
# <python Blender> temple_mix.py <папка запекания> <папка текстур> [яркость] [части…]
import sys, os, zlib, struct
import numpy as np
SRC, DST = sys.argv[1:3]; EXP = float(sys.argv[3]) if len(sys.argv) > 3 else 1.9; PART = sys.argv[4:] or ['arch', 'dome', 'wall', 'floor', 'flora']
s3, s6, s2 = 3 ** -.5, 6 ** -.5, 2 ** -.5
HL = np.array([((2 / 3) ** .5, 0, s3), (-s6, s2, s3), (-s6, -s2, s3)], 'f4')
def png(p, a):                                      # 8 бит RGB; строки Blender идут снизу вверх
    a = a[::-1]; h, w, _ = a.shape; raw = np.zeros((h, w * 3 + 1), 'u1'); raw[:, 1:] = a.reshape(h, -1)
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(p, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw.tobytes(), 6)) + ch(b'IEND', b''))
def blur(a, m):                                     # шум света: 3×3 только внутри островов (m — занятые точки)
    A = np.zeros_like(a); W = np.zeros(m.shape, 'f4')
    for dy, wy in ((-1, .6), (0, 1), (1, .6)):
        for dx, wx in ((-1, .6), (0, 1), (1, .6)): mm = np.roll(m, (dy, dx), (0, 1)) * wy * wx; A += np.roll(a, (dy, dx), (0, 1)) * mm[..., None]; W += mm
    return np.where(m[..., None] > 0, A / np.maximum(W, 1e-6)[..., None], a)
def up2(a):                                         # ×2 с билинейным сглаживанием
    h, w, c = a.shape; o = np.empty((h * 2, w * 2, c), 'f4'); r = np.concatenate([a[:, :1], a, a[:, -1:]], 1); x = np.empty((h, w * 2, c), 'f4'); x[:, 0::2] = .75 * a + .25 * r[:, :-2]; x[:, 1::2] = .75 * a + .25 * r[:, 2:]
    r = np.concatenate([x[:1], x, x[-1:]], 0); o[0::2] = .75 * x + .25 * r[:-2]; o[1::2] = .75 * x + .25 * r[2:]; return o
os.makedirs(DST, exist_ok=True)
for k in PART:
    ld = lambda n: np.load(os.path.join(SRC, f'{k}_{n}.npy')).astype('f4'); c = ld('color'); n = ld('normal') * 2 - 1; n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-4)
    if k in ('arch', 'wall', 'dome'):                # рельеф для бликов в игре — вдвое мельче цвета
        h = (n[0::2, 0::2] + n[1::2, 0::2] + n[0::2, 1::2] + n[1::2, 1::2]); h /= np.maximum(np.linalg.norm(h, axis=2, keepdims=True), 1e-4); o_ = (c[0::2, 0::2].sum(2) > 0).astype('f4'); h = blur(blur(h, o_), o_); h /= np.maximum(np.linalg.norm(h, axis=2, keepdims=True), 1e-4); png(os.path.join(DST, f'temple_{k}_n.png'), ((h * .5 + .5) * 255 + .5).astype('u1')); del h
    n[..., :2] *= 1.35; n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-4)   # резьба контрастнее в запечённом свете
    L = np.zeros_like(c); W = np.zeros(c.shape[:2], 'f4')
    for b in range(3):
        l = ld(f'light{b}'); l = np.minimum(l, 6); m = (l.sum(2) > 0).astype('f4'); w = np.clip(n @ HL[b], 0, 1) ** 2.6; l = blur(l, m)
        while l.shape[0] < c.shape[0]: l = up2(l)
        L += l * w[..., None]; W += w
    L /= np.maximum(W, 1e-3)[..., None]; y = L.mean(2, keepdims=True); L *= (np.maximum(y, 2e-3) / .22) ** -.20   # тени мягче, ярко освещённое спокойнее
    a = c * L * EXP * {'flora': 1.35, 'floor': 1.2}.get(k, 1)
    a = np.where(a < .6, a, .6 + .4 * (1 - np.exp(-(a - .6) / .4)))   # мягкий потолок яркости
    if os.path.exists(os.path.join(SRC, k + '_emit.npy')): a = np.maximum(a, np.clip(ld('emit'), 0, 1))
    s = np.where(a <= .0031308, a * 12.92, 1.055 * np.power(np.maximum(a, 1e-6), 1 / 2.4) - .055); png(os.path.join(DST, f'temple_{k}.png'), (np.clip(s, 0, 1) * 255 + .5).astype('u1')); print('[M]', k, c.shape, 'среднее %.3f' % a.mean(), 'светлее 0.95: %.1f%%' % ((a.max(2) > .95).mean() * 100), flush=True)
