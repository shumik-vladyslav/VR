# Вырезает картинки в золотых рамках с фото алтаря (красный фон, ряды рамок) в отдельные PNG.
# Рамки находятся сами: «не красный фон» по столбцам и строкам внутри поля, широкие полосы — рамки,
# узкие (орнамент-разделитель между створками) отбрасываются. Створки — по большим промежуткам между столбцами.
# Пишет parts/<створка>_<ряд>_<столбец>.png (рамка вместе с картинкой), parts.json (пиксели рамок и створок)
# и wall.png — фон алтаря, где места рамок залиты красным фоном (рамки в сцене стоят отдельно, объёмом).
# Запуск: blender.exe --background --factory-startup --python cut_altar.py -- <папка с source.jpg> [--preview <папка>]
import bpy, sys, os, json
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
d = argv[0]
prev = argv[argv.index("--preview") + 1] if "--preview" in argv else ""

im = bpy.data.images.load(os.path.join(d, "source.jpg"))
W, H = im.size
px = np.empty(W * H * 4, np.float32); im.pixels.foreach_get(px)
src = px.reshape(H, W, 4)[::-1, :, :3].copy()   # строки сверху вниз

# цвет красного фона — медиана левого верхнего угла (там только фон)
bg = np.median(src[5:60, 5:200].reshape(-1, 3), axis=0)
dist = np.abs(src - bg).sum(axis=-1)
notbg = dist > 0.18

def runs(profile, thr, min_len):
    on = profile > thr
    out = []; s = None
    for i, v in enumerate(on):
        if v and s is None: s = i
        if not v and s is not None:
            if i - s >= min_len: out.append([s, i])
            s = None
    if s is not None and len(on) - s >= min_len: out.append([s, len(on)])
    return out

# 1) грубо: строки, где много «не фона» — ряды рамок (орнамент рамки поля — тонкие полосы, их отсекает min_len)
rowp = notbg.mean(axis=1)
rows = runs(rowp, 0.45, 40)
print("ROWS", rows)
# 2) столбцы считаем только внутри рядов рамок
band = np.zeros(H, bool)
for a, b in rows: band[a:b] = True
colp = notbg[band].mean(axis=0)
cols = runs(colp, 0.6, 40)
print("COLS", len(cols), cols)

# створки: разрыв между соседними столбцами заметно больше обычного
gaps = [cols[i + 1][0] - cols[i][1] for i in range(len(cols) - 1)]
med = float(np.median(gaps))
wings = [[0]]
for i, g in enumerate(gaps):
    if g > med * 1.8: wings.append([])
    wings[-1].append(i + 1)
names = ["left", "center", "right"] if len(wings) == 3 else ["w%d" % i for i in range(len(wings))]
print("WINGS", [len(w) for w in wings], "gap", med)

def save_png(path, arr):
    h, w = arr.shape[:2]
    if arr.shape[2] == 3:
        arr = np.concatenate([arr, np.ones((h, w, 1), np.float32)], axis=-1)
    img = bpy.data.images.new("tmp", w, h, alpha=True)
    img.pixels.foreach_set(arr[::-1].astype(np.float32).ravel())
    img.filepath_raw = path; img.file_format = "PNG"; img.save()
    bpy.data.images.remove(img)

out_dir = os.path.join(d, "parts")
os.makedirs(out_dir, exist_ok=True)
wall = src.copy()
parts = []
for wi, wc in enumerate(wings):
    for ri, (y0, y1) in enumerate(rows):
        for k, ci in enumerate(wc):
            x0, x1 = cols[ci]
            # уточнить рамку внутри ячейки: края по «не фону»
            cell = notbg[y0:y1, x0:x1]
            ys = np.where(cell.mean(axis=1) > 0.5)[0]; xs = np.where(cell.mean(axis=0) > 0.5)[0]
            fy0, fy1 = y0 + ys[0], y0 + ys[-1] + 1
            fx0, fx1 = x0 + xs[0], x0 + xs[-1] + 1
            pid = "%s_%d_%d" % (names[wi], ri + 1, k + 1)
            save_png(os.path.join(out_dir, pid + ".png"), src[fy0:fy1, fx0:fx1])
            parts.append({"id": pid, "wing": names[wi], "row": ri, "col": k,
                          "x0": int(fx0), "y0": int(fy0), "x1": int(fx1), "y1": int(fy1)})

wing_x = []
for wc in wings:
    wing_x.append([int(cols[wc[0]][0]), int(cols[wc[-1]][1])])
# фон под рамками створки (вместе с тенями от рамок в щелях) — сплошной красный
m = 5
for x0, x1 in wing_x:
    wall[rows[0][0] - m:rows[-1][1] + m, x0 - m:x1 + m] = bg
save_png(os.path.join(d, "wall.png"), wall)
json.dump({"source": "source.jpg", "size": [W, H], "bg": [float(c) for c in bg],
           "wings": [{"name": names[i], "x0": wing_x[i][0], "x1": wing_x[i][1]} for i in range(len(wings))],
           "rows": rows, "parts": parts},
          open(os.path.join(d, "parts.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("PARTS", len(parts))

if prev:
    os.makedirs(prev, exist_ok=True)
    # лист: исходник с найденными рамками (зелёные края)
    sheet = src.copy()
    for p in parts:
        sheet[p["y0"]:p["y1"], [p["x0"], p["x1"] - 1]] = [0, 1, 0]
        sheet[[p["y0"], p["y1"] - 1], p["x0"]:p["x1"]] = [0, 1, 0]
    save_png(os.path.join(prev, "altar_frames.png"), sheet)
