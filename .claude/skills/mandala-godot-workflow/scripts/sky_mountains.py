# Панорама «Небо и горы» для фона (textures/space/mountains.png): настоящий 3D-рельеф в Cycles, а не рисунок.
# Наблюдатель стоит в долине; вокруг кольцо гор: ближние гряды в лесу, дальние высокие, в снегу и голубой дымке.
# Небо — физическое (Sky Texture, многократное рассеяние) с солнцем; дымка — по расстоянию в материале рельефа.
# Равнопромежуточная проекция с центром «вперёд» — как читает её PanoramaSkyMaterial в Godot
# (Blender +Y = Godot −Z, Blender +X = Godot +X).
# Запуск: blender --background --factory-startup --python sky_mountains.py -- <out.png> [--res 4096] [--samples 32] [--sun-elev 26] [--sun-az 95] [--seed 7] [--exposure -3]
import bpy, sys, math
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
def arg(name, default):
    return type(default)(argv[argv.index(name) + 1]) if name in argv else default
RES = arg("--res", 4096)
SAMPLES = arg("--samples", 48)
EXPOSURE = arg("--exposure", -3.0)
SUN_ELEV = arg("--sun-elev", 26.0)      # высота солнца, °
SUN_AZ = arg("--sun-az", 95.0)          # азимут солнца от «вперёд» (+Y) вправо (+X), °
SEED = arg("--seed", 7)

# ---------- рельеф ----------
N = 2000                 # вершин по стороне
L = 56000.0              # размер участка, м
rng = np.random.default_rng(SEED)

def value_noise(x, y, perm_seed):
    # плавный шум на целочисленной решётке (хэш через перестановку), x, y — массивы
    r = np.random.default_rng(perm_seed)
    perm = r.permutation(1024)
    perm = np.concatenate([perm, perm])
    vals = r.random(1024)
    xi = np.floor(x).astype(np.int64); yi = np.floor(y).astype(np.int64)
    xf = x - xi; yf = y - yi
    u = xf * xf * xf * (xf * (xf * 6 - 15) + 10); v = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
    def h(ix, iy):
        return vals[perm[(perm[ix & 1023] + iy) & 1023]]
    a = h(xi, yi); b = h(xi + 1, yi); c = h(xi, yi + 1); d = h(xi + 1, yi + 1)
    return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v

def fbm(x, y, oct, seed, lac=2.0, gain=0.5):
    s = np.zeros_like(x); amp = 0.5; f = 1.0
    for i in range(oct):
        s += amp * value_noise(x * f, y * f, seed + i)
        f *= lac; amp *= gain
    return s

def ridged(x, y, oct, seed):
    # ридж-мультифрактал: острые гребни, мелкие гребни сильнее на крутых местах (вес от предыдущей октавы)
    s = np.zeros_like(x); w = np.ones_like(x); amp = 0.5; f = 1.0
    for i in range(oct):
        n = 1.0 - np.abs(value_noise(x * f, y * f, seed + 100 + i) * 2.0 - 1.0)
        n = n * n * w
        s += amp * n
        w = np.clip(n * 1.6, 0.0, 1.0)
        f *= 2.05; amp *= 0.52
    return s

lin = np.linspace(-L / 2, L / 2, N)
X, Y = np.meshgrid(lin, lin)
R = np.sqrt(X * X + Y * Y)
# искажение координат — гряды изгибаются естественно
k = 1.0 / 9000.0
wx = (fbm(X * k * 0.6, Y * k * 0.6, 4, SEED + 11) - 0.5) * 2.2
wy = (fbm(X * k * 0.6 + 7.3, Y * k * 0.6 + 2.1, 4, SEED + 23) - 0.5) * 2.2
mx = X * k + wx; my = Y * k + wy
mount = ridged(mx, my, 9, SEED)                     # 0…~1
# кольцо: в середине долина (радиус ~1.3 км), горы встают к 3.5 км, дальние ещё выше
ring = np.clip((R - 1300.0) / 2400.0, 0.0, 1.0)
ring = ring * ring * (3 - 2 * ring)
far = np.clip((R - 4000.0) / 14000.0, 0.0, 1.0)
# острее вершины: степень поднимает пики и опускает седловины
height = np.power(mount, 1.5) * (2600.0 + 4200.0 * far) * ring
# холмы и неровности в долине
height += (fbm(X / 1400.0, Y / 1400.0, 6, SEED + 50) - 0.5) * 320.0 * (0.6 + ring)
height += ring * 350.0
# долина у наблюдателя — пологая, чуть ниже
height -= 60.0 * (1.0 - ring)

# сетка
verts = np.stack([X.ravel(), Y.ravel(), height.ravel()], axis=1).astype(np.float32)
ii, jj = np.meshgrid(np.arange(N - 1), np.arange(N - 1))
a = (jj * N + ii).ravel()
faces = np.stack([a, a + 1, a + N + 1, a + N], axis=1)
mesh = bpy.data.meshes.new("terrain")
mesh.from_pydata(verts, [], faces)
mesh.update()
mesh.shade_smooth()
terrain = bpy.data.objects.new("terrain", mesh)
bpy.context.scene.collection.objects.link(terrain)
cam_z = float(height[N // 2, N // 2]) + 380.0   # как с холма над долиной: видно и долину, и горы
for rr in (3000, 6000, 10000, 15000, 25000):
    m_ = np.abs(R - rr) < 300
    print("RING", rr, "h p50", float(np.median(height[m_])), "p90", float(np.percentile(height[m_], 90)), "max", float(height[m_].max()))
print("MOUNT", float(mount.min()), float(np.median(mount)), float(mount.max()))

# ---------- материал: скалы, лес, луга, снег по высоте и крутизне + дымка по расстоянию ----------
mat = bpy.data.materials.new("terrain"); mat.use_nodes = True
nt = mat.node_tree; nd = nt.nodes; ln = nt.links
nd.clear()
def node(t, **kw):
    n = nd.new(t)
    for k_, v in kw.items(): setattr(n, k_, v)
    return n
def math_n(op, a_, b_=None, clamp=False):
    n = node("ShaderNodeMath", operation=op, use_clamp=clamp)
    for i, v in enumerate([a_, b_]):
        if v is None: continue
        if isinstance(v, (int, float)): n.inputs[i].default_value = v
        else: ln.new(v, n.inputs[i])
    return n.outputs[0]
def mapr(v, a_, b_, smooth=True):
    n = node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP" if smooth else "LINEAR", clamp=True)
    ln.new(v, n.inputs["Value"]); n.inputs["From Min"].default_value = a_; n.inputs["From Max"].default_value = b_
    return n.outputs["Result"]
def mixc(fac, c1, c2):
    n = node("ShaderNodeMix", data_type="RGBA", blend_type="MIX", clamp_factor=True)
    ln.new(fac, n.inputs["Factor"])
    for sock, c in ((n.inputs[6], c1), (n.inputs[7], c2)):
        if isinstance(c, tuple): sock.default_value = c
        else: ln.new(c, sock)
    return n.outputs[2]

geo = node("ShaderNodeNewGeometry")
sep = node("ShaderNodeSeparateXYZ"); ln.new(geo.outputs["Position"], sep.inputs[0])
nsep = node("ShaderNodeSeparateXYZ"); ln.new(geo.outputs["Normal"], nsep.inputs[0])
z = sep.outputs["Z"]; nz = nsep.outputs["Z"]
noise_big = node("ShaderNodeTexNoise"); noise_big.inputs["Scale"].default_value = 0.0012
noise_big.inputs["Detail"].default_value = 8.0
ln.new(geo.outputs["Position"], noise_big.inputs["Vector"])
noise_small = node("ShaderNodeTexNoise"); noise_small.inputs["Scale"].default_value = 0.02
noise_small.inputs["Detail"].default_value = 10.0; noise_small.inputs["Roughness"].default_value = 0.65
ln.new(geo.outputs["Position"], noise_small.inputs["Vector"])
nb = noise_big.outputs["Fac"]; ns = noise_small.outputs["Fac"]

# камень: серо-бурый, с пластами породы (полосы по высоте, изогнутые шумом)
wave = node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z")
wave.inputs["Scale"].default_value = 0.004
wave.inputs["Distortion"].default_value = 6.0
wave.inputs["Detail"].default_value = 4.0
ln.new(geo.outputs["Position"], wave.inputs["Vector"])
rock = mixc(ns, (0.03, 0.03, 0.03, 1), (0.13, 0.12, 0.11, 1))
rock = mixc(mapr(wave.outputs["Fac"], 0.3, 0.7), rock, mixc(ns, (0.07, 0.055, 0.045, 1), (0.17, 0.14, 0.11, 1)))
rock = mixc(mapr(nb, 0.4, 0.7), rock, (0.13, 0.12, 0.12, 1))
# лес и луга
# кроны: мелкие пятна (~15 м) — лес не сплошная заливка
crown = node("ShaderNodeTexVoronoi"); crown.inputs["Scale"].default_value = 0.12
ln.new(geo.outputs["Position"], crown.inputs["Vector"])
cr = mapr(crown.outputs["Distance"], 0.0, 0.6)
forest = mixc(cr, (0.04, 0.08, 0.03, 1), (0.008, 0.02, 0.01, 1))
meadow = mixc(nb, (0.06, 0.12, 0.035, 1), (0.13, 0.18, 0.06, 1))
# пятна леса по шуму, выше по склонам леса больше
patch = node("ShaderNodeTexNoise"); patch.inputs["Scale"].default_value = 0.004; patch.inputs["Detail"].default_value = 6.0
ln.new(geo.outputs["Position"], patch.inputs["Vector"])
low = mixc(mapr(math_n("ADD", patch.outputs["Fac"], math_n("MULTIPLY", z, 0.0004)), 0.44, 0.5), meadow, forest)
# где растёт лес: ниже границы леса и не на круче
tree_line = math_n("ADD", 1300.0, math_n("MULTIPLY", nb, 700.0))
veg = math_n("MULTIPLY", mapr(math_n("SUBTRACT", tree_line, z), 0.0, 250.0), mapr(nz, 0.62, 0.8))
col = mixc(veg, rock, low)
# снег: выше снеговой линии и на не слишком крутых местах
snow_line = math_n("ADD", 2300.0, math_n("MULTIPLY", math_n("SUBTRACT", nb, 0.5), 1200.0))
snow = math_n("MULTIPLY", mapr(math_n("SUBTRACT", z, snow_line), -200.0, 200.0), mapr(math_n("ADD", nz, math_n("MULTIPLY", ns, 0.3)), 0.42, 0.62))
col = mixc(snow, col, (0.85, 0.87, 0.92, 1))

bsdf = node("ShaderNodeBsdfPrincipled")
ln.new(col, bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.85
bump = node("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.45; bump.inputs["Distance"].default_value = 30.0
bh = math_n("ADD", ns, math_n("MULTIPLY", math_n("SUBTRACT", 1.0, cr), math_n("MULTIPLY", veg, 0.2)))
# на лугах и в лесу рельеф ровнее — иначе вблизи трава выглядит пузырчатым ковром
ln.new(math_n("MULTIPLY", 0.45, math_n("SUBTRACT", 1.0, math_n("MULTIPLY", veg, 0.85))), bump.inputs["Strength"])
ln.new(bh, bump.inputs["Height"]); ln.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

# воздушная перспектива: чем дальше, тем больше цвета неба у горизонта
camd = node("ShaderNodeCameraData")
haze_f = math_n("SUBTRACT", 1.0, math_n("POWER", 2.718, math_n("DIVIDE", camd.outputs["View Distance"], -30000.0)))
haze_f = math_n("MULTIPLY", haze_f, 0.75, clamp=True)
haze = node("ShaderNodeEmission"); haze.inputs["Color"].default_value = (0.42, 0.58, 0.85, 1); haze.inputs["Strength"].default_value = 0.9
mix = node("ShaderNodeMixShader")
ln.new(haze_f, mix.inputs[0]); ln.new(bsdf.outputs[0], mix.inputs[1]); ln.new(haze.outputs[0], mix.inputs[2])
outn = node("ShaderNodeOutputMaterial"); ln.new(mix.outputs[0], outn.inputs["Surface"])
terrain.data.materials.append(mat)

# ---------- небо ----------
world = bpy.data.worlds.new("sky"); world.use_nodes = True
bpy.context.scene.world = world
wn = world.node_tree.nodes; wl = world.node_tree.links
wn.clear()
sky = wn.new("ShaderNodeTexSky")
sky.sky_type = "MULTIPLE_SCATTERING"
sky.sun_disc = True
sky.sun_elevation = math.radians(SUN_ELEV)
sky.sun_rotation = math.radians(-SUN_AZ)
sky.altitude = 1500.0
bg = wn.new("ShaderNodeBackground"); bg.inputs["Strength"].default_value = 1.0
wo = wn.new("ShaderNodeOutputWorld")
wl.new(sky.outputs[0], bg.inputs[0]); wl.new(bg.outputs[0], wo.inputs[0])

# ---------- камера-панорама ----------
camd_ = bpy.data.cameras.new("pano")
camd_.type = "PANO"
camd_.panorama_type = "EQUIRECTANGULAR"
camd_.clip_start = 1.0
camd_.clip_end = 200000.0   # горы — за десятки километров (по умолчанию камера видит лишь 100 м)
cam = bpy.data.objects.new("pano", camd_)
cam.location = (0.0, 0.0, cam_z)
cam.rotation_euler = (math.pi / 2, 0.0, 0.0)   # смотрит вдоль +Y (= вперёд в Godot)
bpy.context.scene.collection.objects.link(cam)
sc = bpy.context.scene
sc.camera = cam

# ---------- рендер ----------
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = SAMPLES
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 4
sc.render.resolution_x = RES
sc.render.resolution_y = RES // 2
sc.render.resolution_percentage = 100
try:
    sc.view_settings.view_transform = "AgX"
except Exception:
    pass
sc.view_settings.exposure = EXPOSURE
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGB"
sc.render.filepath = out
print("TERRAIN", N, "cam_z", cam_z, "max h", float(height.max()))
bpy.ops.render.render(write_still=True)
# верхняя и нижняя строки панорамы — одна точка (зенит, надир), рендер даёт там полосу: копируем соседнюю
img = bpy.data.images.load(out)
w_, h_ = img.size
px = np.empty(w_ * h_ * 4, np.float32); img.pixels.foreach_get(px)
px = px.reshape(h_, w_, 4)
e_ = max(3, h_ // 80)
px[-e_:] = px[-e_ - 1]; px[:e_] = px[e_]
img.pixels.foreach_set(px.ravel()); img.save()
print("RENDERED", out)
