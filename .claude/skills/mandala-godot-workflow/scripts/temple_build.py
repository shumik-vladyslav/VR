# Зал индуистского храма (мандапа) для фона «Храм»: строит четверть зала, остальные три — её повороты на 90°.
# blender -b --factory-startup --python temple_build.py -- <папка вывода> preview [spp] | bake [размер] [spp]
# TEMPLE=2 (по умолчанию, стоит в игре) — белый мрамор (в духе храмов Дилвары): свои колонны, арки-тораны, купол, пол и дневной свет; TEMPLE=1 — тёплый песчаник с золотом (не выбран).
# Размеры — в метрах «Теургии 1»: чистый круг радиусом ~12, пол z=0, купол до 17.5. Вперёд (−Z Godot) = +Y Blender.
import bpy, sys, math, json, os, time
import numpy as np
A = sys.argv[sys.argv.index('--') + 1:]
OUT, MODE = A[0], A[1]
ST = int(os.environ.get('TEMPLE', '2')); M2 = ST == 2      # какой храм строим
os.makedirs(OUT, exist_ok=True)
T0 = time.time()
def log(*a): print('[T] %5.1fс' % (time.time() - T0), *a, flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
SC = bpy.context.scene
pi, cos, sin = math.pi, math.cos, math.sin
rng = np.random.default_rng(7)

# ---------- рельефы (карты высот) — temple_relief.py ----------
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import temple_relief
def img(name, h):
    n = h.shape[0]; I = bpy.data.images.new(name, n, n, float_buffer=True, is_data=True); a = np.ones((n, n, 4), 'f4'); a[..., :3] = h[..., None]; I.use_half_precision = False; I.pixels.foreach_set(a.ravel()); I.update(); q = np.empty(n * n * 4, 'f4'); I.pixels.foreach_get(q); assert abs(q.reshape(n, n, 4)[..., 0] - h).max() < 1e-6; return I
IM = {k: img(k, h) for k, h in temple_relief.load(os.path.join(OUT, '..')).items()}
log('рельефы')
STONE_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../../../mandala_/textures/temple/_stone')
def photo(name, power=1., chroma=.6, data=False):
    """фото камня → множитель к цвету материала (среднее 1): рисунок и прожилки настоящие, общий тон задаёт материал"""
    I = bpy.data.images.load(os.path.abspath(os.path.join(STONE_DIR, name + '.jpg'))); n = I.size[0]
    if data: I.colorspace_settings.name = 'Non-Color'; return I
    a = np.empty(n * n * 4, 'f4'); I.pixels.foreach_get(a); a = a.reshape(n, n, 4)[::1, :, :3]; a = np.where(a < .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4); L = a @ np.array((.2126, .7152, .0722), 'f4'); L = L[..., None]
    c = (a / a.mean((0, 1))) / np.maximum(L / L.mean(), 1e-3); q = np.clip((L / L.mean()) ** power, .12, 5) * (1 + (c - 1) * chroma); o = np.ones((n, n, 4), 'f4'); o[..., :3] = q / q.mean(); J = bpy.data.images.new('ph_' + name, n, n, float_buffer=True, is_data=True); J.pixels.foreach_set(o.ravel()); J.pack(); return J
PH = {'sand': (photo('sand', 1.25, .35), 2.0, photo('sand_disp', data=True), .010), 'black': (photo('marble_black', .55), 1.5, None, 0)}
if M2: PH.update(white=(photo('marble_white', 1.6), 1.9, None, 0), grey=(photo('marble_grey', .42, .3), 2.3, None, 0))
log('фото камня')

# ---------- материалы: только рассеянный цвет (свет запекается), золото помечено для блеска в Godot ----------
MATS = {}
def mat(name, col, var=.12, relief=None, depth=.05, rep=(1, 1), dark=.45, edge=None, emit=0, grain=.004, blocks=False, wear=.5, dirt=.6, soft=.012, ph=None):
    """камень: зерно, пятна и слои, кладка (blocks), светлые потёртые рёбра (wear), грязь в углублениях (dirt); рельеф — bump по развёртке detail"""
    m = bpy.data.materials.new(name); MATS[name] = m; m.use_nodes = True; t = m.node_tree; t.nodes.clear(); ln = t.links.new
    def nw(k, **kw):
        n = t.nodes.new(k)
        for a, v in kw.items():
            if a[0] == '_': setattr(n, a[1:], v)
            else: n.inputs[a.replace('0', ' ')].default_value = v
        return n
    def ramp(x, a, b, lo, hi): n = nw('ShaderNodeMapRange', _interpolation_type='SMOOTHSTEP'); [setattr(n.inputs[i], 'default_value', v) for i, v in ((1, a), (2, b), (3, lo), (4, hi))]; ln(x, n.inputs[0]); return n.outputs[0]
    def mul(a, b): n = nw('ShaderNodeMath', _operation='MULTIPLY'); ln(a, n.inputs[0]); ln(b, n.inputs[1]) if not isinstance(b, float) else setattr(n.inputs[1], 'default_value', b); return n.outputs[0]
    def scale(c, k): n = nw('ShaderNodeVectorMath', _operation='SCALE'); ln(c, n.inputs[0]); ln(k, n.inputs['Scale']); return n.outputs[0]
    def noise(sc, det, vec, rough=.55, dist=0.): n = nw('ShaderNodeTexNoise', Scale=sc, Detail=det, Roughness=rough, Distortion=dist); ln(vec, n.inputs['Vector']); return n.outputs[0]
    o = nw('ShaderNodeOutputMaterial')
    if emit: e = nw('ShaderNodeEmission'); e.inputs[0].default_value = (*col, 1); e.inputs[1].default_value = emit; ln(e.outputs[0], o.inputs[0]); return m
    d = nw('ShaderNodeBsdfDiffuse'); ln(d.outputs[0], o.inputs[0]); g = nw('ShaderNodeNewGeometry'); P_ = g.outputs['Position']
    base = nw('ShaderNodeVectorMath', _operation='SCALE', _name='BASE'); base.inputs[0].default_value = col; base.inputs['Scale'].default_value = 1; c = base.outputs[0]
    if ph:                                           # фото ложится со всех сторон (box), без развёртки
        im, tile, disp, dd = PH[ph]; pm = nw('ShaderNodeMapping'); pm.inputs['Scale'].default_value = (1 / tile,) * 3; pm.inputs['Location'].default_value = (.13, .27, .41); tc = nw('ShaderNodeTexCoord'); ln(tc.outputs['Object'], pm.inputs[0])   # box берёт нормаль объекта — координаты тоже объекта, иначе на повёрнутых четвертях фото тянется
        def box_(I): n = nw('ShaderNodeTexImage', _image=I, _projection='BOX', _projection_blend=.25); ln(pm.outputs[0], n.inputs[0]); return n.outputs[0]
        pv = nw('ShaderNodeVectorMath', _operation='MULTIPLY'); ln(c, pv.inputs[0]); ln(box_(im), pv.inputs[1]); c = pv.outputs[0]; var *= .45
    lay = nw('ShaderNodeMapping'); lay.inputs['Scale'].default_value = (.35, .35, 2.2); ln(P_, lay.inputs[0])          # слои песчаника
    big = noise(.55, 5, P_); strata = noise(1.6, 6, lay.outputs[0], .6, .6); fine = noise(38, 4, P_, .7); mid = noise(7, 6, P_, .65)
    c = scale(c, mul(mul(ramp(big, .32, .68, 1 - var, 1 + var), ramp(strata, .3, .7, 1 - var * .8, 1 + var * .8)), mul(ramp(mid, .3, .7, 1 - var * .5, 1 + var * .5), ramp(fine, .25, .75, 1 - var * .7, 1 + var * .7))))
    bev = nw('ShaderNodeBevel', _samples=6); bev.inputs['Radius'].default_value = soft; N_ = bev.outputs[0]
    def bump(h, dist): 
        nonlocal N_
        b = nw('ShaderNodeBump'); b.inputs['Strength'].default_value = 1; b.inputs['Distance'].default_value = dist; ln(h, b.inputs['Height']); ln(N_, b.inputs['Normal']); N_ = b.outputs[0]
    if ph and disp: bump(box_(disp), dd)
    if grain: bump(fine, grain); bump(ramp(mid, .28, .42, 0, 1), grain * 1.6)     # зерно и мелкие сколы
    if blocks:                                       # кладка: швы и свой оттенок у каждого блока (x+y — вдоль любой стены)
        sp = nw('ShaderNodeSeparateXYZ'); ln(P_, sp.inputs[0]); ad = nw('ShaderNodeMath', _operation='ADD'); ln(sp.outputs[0], ad.inputs[0]); ln(sp.outputs[1], ad.inputs[1]); cb = nw('ShaderNodeCombineXYZ'); ln(ad.outputs[0], cb.inputs[0]); ln(sp.outputs[2], cb.inputs[1])
        br = nw('ShaderNodeTexBrick'); br.inputs['Scale'].default_value = 1; br.inputs['Brick Width'].default_value = 1.32; br.inputs['Row Height'].default_value = .56; br.inputs['Mortar Size'].default_value = .009; br.inputs['Mortar Smooth'].default_value = .35; br.inputs['Color1'].default_value = (.80, .80, .80, 1); br.inputs['Color2'].default_value = (1.16, 1.16, 1.16, 1); br.inputs['Mortar'].default_value = (.98, .98, .98, 1); ln(cb.outputs[0], br.inputs['Vector'])
        vm = nw('ShaderNodeVectorMath', _operation='MULTIPLY'); ln(c, vm.inputs[0]); ln(br.outputs[0], vm.inputs[1]); c = scale(vm.outputs[0], ramp(br.outputs[1], 0, 1, 1, .42)); inv = ramp(br.outputs[1], 0, 1, 1, 0); bump(inv, .022)
    if relief:
        uv = nw('ShaderNodeUVMap', _uv_map='detail'); mp = nw('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (*rep, 1); ln(uv.outputs[0], mp.inputs[0]); ti = nw('ShaderNodeTexImage', _image=IM[relief], _interpolation='Cubic'); ln(mp.outputs[0], ti.inputs[0])
        bump(ti.outputs[0], depth); mx = nw('ShaderNodeMix', _data_type='RGBA', _blend_type='MULTIPLY'); mx.inputs['Factor'].default_value = 1; ln(c, mx.inputs['A'])
        cr = nw('ShaderNodeValToRGB'); e = cr.color_ramp.elements; e[0].color = (dark, dark * .78, dark * .62, 1) if not M2 else (dark, dark * .94, dark * .85, 1); e[1].position = .62 if edge is None else .30; e[0].position = .0 if edge is None else .10; e[1].color = (*(edge or (1.14, 1.10, 1.05)), 1); ln(ti.outputs[0], cr.inputs[0]); ln(cr.outputs[0], mx.inputs['B']); c = mx.outputs['Result']
        if relief == 'jali': e = nw('ShaderNodeEmission'); e.inputs[1].default_value = 1.; sz = nw('ShaderNodeSeparateXYZ'); ln(P_, sz.inputs[0]); hr = nw('ShaderNodeValToRGB'); hr.color_ramp.elements[0].color = (1, .80, .52, 1) if not M2 else (1, .95, .86, 1); hr.color_ramp.elements[1].color = (.62, .76, .95, 1) if not M2 else (.50, .74, 1, 1); ln(ramp(sz.outputs[2], 2.4, 6.9, 0, 1), hr.inputs[0]); ln(hr.outputs[0], e.inputs[0]); ms = nw('ShaderNodeMixShader'); ln(ti.outputs[0], ms.inputs[0]); ln(e.outputs[0], ms.inputs[1]); ln(d.outputs[0], ms.inputs[2]); ln(ms.outputs[0], o.inputs[0])
    if wear:                                         # рёбра: скруглённая нормаль расходится с настоящей → светлее
        dt = nw('ShaderNodeVectorMath', _operation='DOT_PRODUCT'); b2 = nw('ShaderNodeBevel', _samples=6); b2.inputs['Radius'].default_value = .035; ln(b2.outputs[0], dt.inputs[0]); ln(g.outputs['Normal'], dt.inputs[1]); c = scale(c, ramp(mul(dt.outputs['Value'], ramp(mid, .3, .7, .985, 1.0)), .90, .995, 1 + wear, 1))
    if dirt:
        ao = nw('ShaderNodeAmbientOcclusion', _samples=8 if not M2 else 4); ao.inputs['Distance'].default_value = .30; am = nw('ShaderNodeMath', _operation='ADD'); ln(ao.outputs['AO'], am.inputs[0]); ln(ramp(mid, .2, .8, -.12, .12), am.inputs[1]); c = scale(c, ramp(am.outputs[0], .15, .80, 1 - dirt, 1))
    ln(N_, d.inputs['Normal']); ln(c, d.inputs['Color']); return m
# цвета и материалы
SP = dict(ph='sand') if not M2 else dict(ph='grey', grain=0); PP = dict(ph='sand') if not M2 else dict(ph='white', grain=0)
STONE = (.56, .395, .25); PALE = (.70, .55, .385); GOLD = (.95, .60, .19); RED = (.36, .040, .028); BLUE = (.025, .085, .17); GREEN = (.05, .19, .11)
if M2: STONE = (.86, .84, .80); PALE = (.90, .88, .845); GOLD = (.93, .60, .21); RED = (.80, .765, .70); BLUE = (.018, .060, .19); GREEN = (.10, .26, .22)
P0 = dict(grain=.0015, wear=.25, dirt=.45) if not M2 else dict(grain=0, wear=0, dirt=.45)          # роспись и золото — гладкие
W_ = dict(wear=.5, dirt=.6) if not M2 else dict(wear=0, dirt=.34, var=.04)
mat('stone', STONE, **SP, **W_); mat('s_block', STONE, blocks=not M2, **SP, **{**W_, 'wear': W_['wear'] * .6}); mat('pale', PALE, **PP, **W_); mat('gold', GOLD, .05, **P0); mat('red', RED, .10, **(P0 if not M2 else {**P0, **PP})); mat('blue', BLUE, .10, **P0); mat('green', GREEN, .10, **P0)
R_ = dict(wear=.3, dirt=.55) if not M2 else dict(wear=0, dirt=.36, var=.04)
DP = 1 if not M2 else 1.6; DK = 1 if not M2 else 1.65                           # в белом мраморе углубления светлее: он просвечивает
mat('s_frieze', STONE, relief='frieze', depth=.10 * DP, dark=.38 * DK, **R_, **SP); mat('s_lattice', STONE, relief='lattice', depth=.05 * DP, dark=.45 * DK, **R_, **SP); mat('s_petals', PALE, relief='petals', depth=.07 * DP, dark=.40 * DK, **R_, **PP); mat('s_medal', STONE, relief='medallion', depth=.11 * DP, dark=.36 * DK, **R_, **SP); mat('s_medal2', PALE, relief='medallion2', depth=.11 * DP, dark=.36 * DK, **R_, **PP)
mat('g_frieze', RED if not M2 else BLUE, relief='frieze', depth=.06, dark=.75, edge=(2.7, 13.5, 6.2) if not M2 else (45, 9.5, 1.3), **P0); mat('g_petals', GOLD, .05, relief='petals', depth=.07, dark=.34, **P0); mat('b_medal', BLUE, relief='medallion', depth=.06, dark=.9, edge=(33, 6.4, 1.05) if not M2 else (48, 10, 1.3), **P0); mat('r_medal', RED, relief='medallion2', depth=.06 if not M2 else .10, dark=.9 if not M2 else .5, edge=(2.6, 14.0, 6.4) if not M2 else (1.1, .86, .45), **P0)
mat('jali', PALE, relief='jali', depth=.10, dark=.8, wear=0, dirt=0); mat('floor', (.050, .036, .031) if not M2 else (.66, .64, .60), .18 if not M2 else .05, grain=0, wear=0, dirt=.35, ph='black' if not M2 else 'white'); mat('floor2', (.48, .36, .25) if not M2 else (.74, .71, .66), .12, wear=.2, **(SP if not M2 else PP))
if M2: mat('inlay', (.030, .032, .038), .10, grain=0, wear=0, dirt=.2, ph='black'); mat('f_medal', (.70, .67, .62), .05, relief='medallion', depth=0, dark=.13, edge=(1, 1, 1), grain=0, wear=0, dirt=.2, ph='white')
FL_ = dict(grain=.02, wear=.4, dirt=.75, soft=.004) if not M2 else dict(grain=0, wear=0, dirt=.45, soft=.004, relief='petals', depth=.035, dark=.50, rep=(1.25, 1)); mat('marigold', (.90, .27, .012), .30 if not M2 else .12, **FL_); mat('marigold2', (.93, .55, .03), .28 if not M2 else .12, **FL_)
mat('f_lotus', (.62, .40, .16) if not M2 else (.70, .62, .48), .06, relief='petals', depth=.0, dark=.10, rep=(.25, 1), grain=0, wear=0, dirt=.3)
def slabs(m, size=1.5):                              # тёмный полированный гранит: плиты своего оттенка, тонкие латунные швы
    t = m.node_tree; nw, ln = t.nodes.new, t.links.new; g = next(n for n in t.nodes if n.type == 'NEW_GEOMETRY'); b = t.nodes['BASE']; d = next(n for n in t.nodes if n.type == 'BSDF_DIFFUSE')
    of = nw('ShaderNodeVectorMath'); of.inputs[1].default_value = (size / 2, size / 2, .3); ln(g.outputs['Position'], of.inputs[0]); ch = nw('ShaderNodeTexChecker'); ch.inputs['Scale'].default_value = 1 / size; ch.inputs[1].default_value = (.115, .034, .024, 1) if not M2 else (.70, .68, .64, 1); ch.inputs[2].default_value = (.042, .034, .031, 1) if not M2 else (.50, .485, .46, 1); ln(of.outputs[0], ch.inputs[0]); ln(ch.outputs[0], b.inputs[0])
    vo = nw('ShaderNodeTexVoronoi'); vo.inputs['Scale'].default_value = 70; ln(g.outputs['Position'], vo.inputs['Vector']); c0 = d.inputs['Color'].links[0].from_socket; mr = nw('ShaderNodeMapRange'); [setattr(mr.inputs[i], 'default_value', v) for i, v in ((1, 0), (2, .9), (3, 1.35 if not M2 else 1.0), (4, .75 if not M2 else 1.0))]; ln(vo.outputs[0], mr.inputs[0]); sc = nw('ShaderNodeVectorMath'); sc.operation = 'SCALE'; ln(c0, sc.inputs[0]); ln(mr.outputs[0], sc.inputs['Scale'])
    br = nw('ShaderNodeTexBrick'); br.offset = 0; br.inputs['Scale'].default_value = 1; br.inputs['Brick Width'].default_value = size; br.inputs['Row Height'].default_value = size; br.inputs['Mortar Size'].default_value = .012; br.inputs['Mortar Smooth'].default_value = .1; ln(of.outputs[0], br.inputs['Vector'])
    mx = nw('ShaderNodeMix'); mx.data_type = 'RGBA'; ln(br.outputs[1], mx.inputs['Factor']); ln(sc.outputs[0], mx.inputs['A']); mx.inputs['B'].default_value = (.60, .38, .13, 1) if not M2 else (.50, .36, .15, 1); ln(mx.outputs['Result'], d.inputs['Color'])
slabs(MATS['floor'])
GOLD_SET = {'gold', 'g_petals'}

# ---------- сборка сеток ----------
PARTS = {'arch': [], 'dome': [], 'wall': [], 'floor': [], 'flora': []}; FLAMES = []
def add(group, V, F, m, uv=None, ang=38):
    """V — точки, F — грани (списки индексов), m — материал или список по граням, uv — по точкам (деталь)"""
    me = bpy.data.meshes.new('m'); me.from_pydata([tuple(map(float, p)) for p in V], [], [tuple(f) for f in F]); names = [m] if isinstance(m, str) else sorted(set(m))
    for x in names: me.materials.append(MATS[x])
    if not isinstance(m, str): me.polygons.foreach_set('material_index', [names.index(x) for x in m])
    l = me.uv_layers.new(name='detail'); uv = np.zeros((len(V), 2)) if uv is None else np.asarray(uv, float); vi = np.empty(len(me.loops), int); me.loops.foreach_get('vertex_index', vi); l.data.foreach_set('uv', uv[vi].ravel().astype('f4'))
    me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(ang)); o = bpy.data.objects.new('o', me); SC.collection.objects.link(o); PARTS[group].append(o); return o
def ngon(n, a, th):
    if n == 0: return a
    s = 2 * pi / n; q = (th + s / 2) % s - s / 2; return a / cos(q)
def loft(group, rows, mats, a0=0., a1=2 * pi, seg=32, urep=4, c=(0, 0, 0), cap=True, keep=None, rad=None, ang=38, off=0.):
    """rows: (z, радиус/полуширина, число граней: 0 — круг); mats — по полосам"""
    full = abs(a1 - a0 - 2 * pi) < 1e-6; J = seg if full else seg + 1; V, U, L = [], [], 0.
    for i, (z, a, n) in enumerate(rows):
        if i: L += math.hypot(z - rows[i - 1][0], a - rows[i - 1][1])
        for j in range(seg + 1):
            t = a0 + (a1 - a0) * j / seg + off; r = (rad(i, a, t) if rad else ngon(n, a, t)); V.append((c[0] + r * cos(t), c[1] + r * sin(t), c[2] + z)); U.append((urep * j / seg, L))
    F, M = [], []; W = seg + 1
    for i in range(len(rows) - 1):
        for j in range(seg):
            q = [i * W + j, i * W + j + 1, (i + 1) * W + j + 1, (i + 1) * W + j]
            if keep and not any(keep(V[k]) for k in q): continue
            F.append(q); M.append(mats[i] if isinstance(mats, (list, tuple)) else mats)
    o = add(group, V, F, M, U, ang)
    if group == 'dome' and seg >= 48:            # кольца купола: прямая полоса вместо дуги — развёртка плотная
        R_ = max(r[1] for r in rows) * .92; man = o.data.uv_layers.new(name='man'); vi = np.empty(len(o.data.loops), int); o.data.loops.foreach_get('vertex_index', vi); L_ = np.repeat(np.cumsum([0] + [math.hypot(rows[i][0] - rows[i - 1][0], rows[i][1] - rows[i - 1][1]) for i in range(1, len(rows))]), seg + 1); T_ = np.tile(np.arange(seg + 1) / seg * (a1 - a0) * R_, len(rows)); man.data.foreach_set('uv', np.stack([T_ + 100, L_ + 100], 1)[vi].ravel().astype('f4'))
    return o
def ext(group, prof, p0, p1, m, unit=1.6, ends=False, ang=30):
    """профиль [(наружу, вверх)] вдоль отрезка p0→p1; «наружу» — вправо от направления"""
    p0, p1 = np.array(p0, float), np.array(p1, float); d = p1 - p0; L = np.linalg.norm(d); d /= L; o = np.array((d[1], -d[0], 0)); V, U, s = [], [], 0.
    H = [0.]
    for i in range(1, len(prof)): H.append(H[-1] + math.hypot(prof[i][0] - prof[i - 1][0], prof[i][1] - prof[i - 1][1]))
    reps = max(1, round(L / unit)); F, M = [], []
    for i in range(len(prof) - 1):          # каждая полоса отдельно: рельеф ложится на неё целиком (v 0..1)
        b = len(V)
        for (q, v) in ((prof[i], 0), (prof[i + 1], 1)):
            for e, u in ((p0, 0), (p1, reps)): V.append(e + o * q[0] + np.array((0, 0, q[1]))); U.append((u, v))
        F.append((b, b + 1, b + 3, b + 2)); M.append(m[i] if isinstance(m, (list, tuple)) else m)
    if ends:
        for e, rev in ((p0, 1), (p1, 0)):
            b = len(V); V += [e + o * q[0] + np.array((0, 0, q[1])) for q in prof]; U += [(0, 0)] * len(prof); f = list(range(b, b + len(prof))); F.append(f[::-1] if rev else f); M.append(M[0])
    return add(group, V, F, M, U, ang)
def quad(group, a, b, c, d, m, uv=((0, 0), (1, 0), (1, 1), (0, 1))): return add(group, [a, b, c, d], [(0, 1, 2, 3)], m, uv)
def box(group, c, h, m, rot=0.):
    V = []; cr, sr = cos(rot), sin(rot)
    for z in (-1, 1):
        for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1)): V.append((c[0] + x * h[0] * cr - y * h[1] * sr, c[1] + x * h[0] * sr + y * h[1] * cr, c[2] + z * h[2]))
    return add(group, V, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], m)
def petal_ring(group, c, R, n, L, w, pitch, m, a0=0., a1=2 * pi, curl=.35, phase=.5, bulge=1):
    """лепестки лотоса: выпуклые листы, растут от окружности R под углом pitch (0 — наружу, 90° — вверх, −90° — вниз)"""
    V, F, U = [], [], []; nn = max(1, round(n * (a1 - a0) / (2 * pi))); gu, gv = 4, 6
    for k in range(nn):
        t = a0 + (a1 - a0) * (k + phase) / nn; o = np.array((cos(t), sin(t), 0)); s = np.array((-sin(t), cos(t), 0)); up = np.array((0, 0, 1.)); b = len(V)
        for j in range(gv + 1):
            v = j / gv; W = w * (.62 + .38 * sin(pi * min(1, v * 1.15)) if v < .5 else (max(0, 1 - ((v - .42) / .58) ** 2.2)) ** .8); p = pitch + curl * v * v * (1 if pitch >= 0 else -1)
            for i in range(gu + 1):
                x = 2 * i / gu - 1; nrm = -o * sin(pitch) + up * cos(pitch); nrm = nrm if pitch >= 0 else -nrm
                q = np.array(c, float) + o * (R + L * v * cos(p)) + up * (L * v * sin(p)) + s * W * x + nrm * (-.28 * w * bulge) * (1 - x * x) * sin(pi * min(1, v + .12)); V.append(q); U.append((i / gu, v))
        for j in range(gv):
            for i in range(gu): a = b + j * 5 + i; F.append((a, a + 1, a + 6, a + 5))
    o = add(group, V, F, m, U, 80); return o
def blooms(P, r, m, gap):
    """гирлянда: отдельные махровые бархатцы вдоль линии"""
    P = [np.array(p, float) for p in P]; L = np.cumsum([0] + [np.linalg.norm(P[i + 1] - P[i]) for i in range(len(P) - 1)]); V, F, U = [], [], []
    for l in np.arange(gap / 2, L[-1], gap):
        i = min(np.searchsorted(L, l) - 1, len(P) - 2); i = max(i, 0); p = P[i] + (P[i + 1] - P[i]) * (l - L[i]) / (L[i + 1] - L[i]); ax = (P[i + 1] - P[i]) / np.linalg.norm(P[i + 1] - P[i]) + rng.normal(0, .22, 3); ax /= np.linalg.norm(ax); a = np.cross(ax, (.31, .77, .55)); a /= np.linalg.norm(a); b = np.cross(ax, a); R = r * rng.uniform(.88, 1.14); b0 = len(V); q0 = rng.random() * 6; n = 10
        rows = ((-.95, .30), (-.78, .74), (-.38, 1.0), (.0, .92), (.38, 1.04), (.78, .74), (.95, .30))   # пышный шар, соседние заходят друг в друга
        for k, (h, w) in enumerate(rows):
            for j in range(n): t = q0 + 2 * pi * (j + .5 * (k % 2)) / n; q = R * w * (1 + (.08 if (j + k) % 2 else -.08)); V.append(p + ax * h * gap * .62 + a * q * cos(t) + b * q * sin(t)); U.append((j / n, k))
        for k in range(len(rows) - 1):
            for j in range(n): F.append((b0 + k * n + j, b0 + k * n + (j + 1) % n, b0 + (k + 1) * n + (j + 1) % n, b0 + (k + 1) * n + j))
        F += [tuple(range(b0, b0 + n))[::-1], tuple(range(b0 + (len(rows) - 1) * n, b0 + len(rows) * n))]
    o = add('flora', V, F, m, U, 50); man = o.data.uv_layers.new(name='man'); R0, H0, uv, b = 2 * pi * r / 10, gap / 5, [], 0   # своя развёртка: у цветка три куска, а не десятки
    for i in range(len(V) // 70):
        x0 = 100 + i * 5
        for k in range(6):
            for j in range(10): uv += [(x0 + j * R0, 100 + k * H0), (x0 + (j + 1) * R0, 100 + k * H0), (x0 + (j + 1) * R0, 100 + (k + 1) * H0), (x0 + j * R0, 100 + (k + 1) * H0)]
        for c, w in ((x0 + 2, .35), (x0 + 3.5, .30)): uv += [(c + r * w * cos(2 * pi * j / 10), 100 + r * w * sin(2 * pi * j / 10)) for j in range(10)]
    dv = []                                          # деталь: 10 лепестков на круг, каждый ряд — свой слой
    for i in range(len(V) // 70):
        for k in range(6):
            for j in range(10): w = .1 * (k % 2) * .5; dv += [(j / 10 + w, k), ((j + 1) / 10 + w, k), ((j + 1) / 10 + w, k + .98), (j / 10 + w, k + .98)]
        dv += [(j / 10, .3) for j in range(20)]
    o.data.uv_layers['detail'].data.foreach_set('uv', np.array(dv, 'f4').ravel())
    assert len(uv) == len(o.data.loops); man.data.foreach_set('uv', np.array(uv, 'f4').ravel()); return o
def tube(group, P, r, m, seg=8, wob=.0):
    P = [np.array(p, float) for p in P]; V, F, U = [], [], []
    for i, p in enumerate(P):
        d = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]; d /= np.linalg.norm(d); a = np.cross(d, (0, 0, 1.)); a = np.cross(d, (1., 0, 0)) if np.linalg.norm(a) < .1 else a; a /= np.linalg.norm(a); b = np.cross(d, a)
        for j in range(seg): q = r * (1 + wob * (rng.random() - .5) + wob * .5 * (-1) ** i); t = 2 * pi * j / seg; V.append(p + a * q * cos(t) + b * q * sin(t)); U.append((j / seg, i))
    for i in range(len(P) - 1):
        for j in range(seg): F.append((i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j))
    F += [tuple(range(seg))[::-1], tuple(range((len(P) - 1) * seg, len(P) * seg))]
    return add(group, V, F, m, U, 70)

S, P, WALL, HB = 12.0, 4.97, 18.0, 8.7          # линия колонн, их шаг, стена, низ балок
def pillar(x, y, half=False, g='arch', k=1.0):
    R = [(0, .98, 4, 'stone'), (.34, .98, 4, 'stone'), (.34, .90, 4, 'stone'), (.50, .80, 4, 's_petals'), (.66, .88, 4, 'gold'), (.76, .88, 4, 'stone'), (.82, .70, 4, 'stone'), (.98, .70, 4, 'stone'), (1.02, .62, 4, 's_medal'), (2.02, .62, 4, 'stone'), (2.06, .69, 4, 'red'), (2.2, .69, 4, 'stone'), (2.24, .62, 4, 's_medal2'), (3.24, .62, 4, 'stone'),
         (3.28, .70, 4, 'gold'), (3.40, .70, 4, 'stone'), (3.46, .58, 8, 's_lattice'), (4.5, .57, 8, 'stone'), (4.55, .66, 16, 'red'), (4.70, .66, 16, 'gold'), (4.76, .54, 16, 'FL'), (5.75, .52, 16, 'stone'), (5.80, .62, 16, 'gold'), (5.90, .62, 16, 'stone'), (5.95, .48, 0, 'g_petals'), (6.10, .62, 0, 'g_petals'), (6.28, .71, 0, 'stone'), (6.46, .66, 0, 'stone'), (6.60, .50, 0, 'gold'), (6.68, .47, 0, 'stone'),
         (6.80, .47, 0, 'stone'), (6.98, .80, 16, 'gold'), (7.10, .82, 16, 'red'), (7.16, .60, 8, 'stone'), (7.24, .80, 4, 's_petals'), (7.52, .90, 4, 'gold'), (7.62, .90, 4, 'stone'), (7.62, .5, 4, 'stone'), (HB + .02, .5, 4, 'stone')]
    if M2:                                           # мраморная: восьмигранный низ с розетками, длинный желобчатый ствол, широкая капитель-лотос
        R = [(0, .98, 4, 'stone'), (.28, .98, 4, 'stone'), (.30, .92, 4, 's_petals'), (.50, .82, 4, 'gold'), (.55, .82, 4, 'stone'), (.60, .84, 8, 'stone'), (.72, .84, 8, 's_petals'), (.92, .72, 8, 'gold'), (.98, .66, 8, 's_medal'), (1.53, .66, 8, 'stone'), (1.58, .74, 8, 'gold'), (1.65, .74, 8, 'stone'), (1.70, .62, 8, 's_medal2'), (2.22, .62, 8, 'stone'), (2.27, .72, 8, 's_petals'), (2.50, .76, 8, 'gold'), (2.56, .76, 8, 'stone'), (2.62, .56, 16, 's_frieze'), (3.02, .56, 16, 'stone'),
             (3.07, .64, 16, 'gold'), (3.14, .53, 16, 'FL'), (4.75, .50, 16, 'stone'), (4.80, .61, 0, 'gold'), (4.87, .61, 0, 'stone'), (4.92, .50, 0, 's_lattice'), (5.42, .50, 0, 'stone'), (5.47, .60, 0, 'gold'), (5.53, .50, 0, 's_petals'), (5.80, .68, 0, 'gold'), (5.87, .68, 0, 'stone'), (5.95, .48, 0, 's_frieze'), (6.30, .48, 0, 'g_petals'), (6.50, .62, 0, 'stone'), (6.60, .50, 0, 'stone'), (6.80, .50, 0, 's_petals'), (7.02, .86, 0, 'gold'), (7.10, .88, 0, 'stone'), (7.18, .72, 8, 's_petals'), (7.46, .92, 4, 'gold'), (7.54, .92, 4, 'stone'), (7.62, .92, 4, 'stone'), (7.62, .5, 4, 'stone'), (HB + .02, .5, 4, 'stone')]
        R2 = []
        for i, q in enumerate(R):
            R2.append(q)
            if q[3] == 'gold' and i + 1 < len(R) and .04 < R[i + 1][0] - q[0] < .13: h_ = R[i + 1][0] - q[0]; a_ = max(q[1], R[i + 1][1]); R2 += [(q[0] + h_ * f, a_ + .035 * math.sin(pi * f) ** .6, q[2], 'gold') for f in (.12, .3, .5, .7, .88)]
        R = R2
    keep = (lambda v: v[1] < WALL + .02) if half else None
    rows = [(r[0], r[1] * k, r[2]) for r in R]; mats = ['pale' if r[3] == 'FL' else r[3] for r in R]
    fl = [i for i, r in enumerate(R) if r[3] == 'FL'][0]
    def rad(i, a, t):
        r = ngon(rows[i][2], a, t)
        if M2 and i in (fl, fl + 1): return a * 1.01 * (1 - .085 * abs(sin(8 * (t - pi / 4))) ** .75)
        return r * (1 - .10 * (round((t - pi / 4) / (2 * pi / 32)) % 2)) if i in (fl, fl + 1) else r
    # рельеф ложится на полосу: v нормируем для «медальонов»
    o = loft(g, rows, mats, a0=pi / 4, a1=pi / 4 + 2 * pi, c=(x, y, 0), keep=keep, rad=rad, seg=32 if not M2 else 64)
    uv = o.data.uv_layers['detail'].data; vs = o.data.vertices
    for f in o.data.polygons:
        nm = o.data.materials[f.material_index].name; zs = [vs[v].co.z for v in f.vertices]; lo, hi = min(zs), max(zs)
        for li, vi in zip(f.loop_indices, f.vertices):
            v = (vs[vi].co.z - lo) / max(hi - lo, 1e-4); u = uv[li].uv[0]; u = u * 2 + .5 if M2 and nm in ('s_medal', 's_medal2') else u; uv[li].uv = (u * (1 if nm in ('s_medal', 's_medal2', 's_lattice') else .5 if nm in ('s_petals', 'g_petals') else 1), v)
    arms = [0, pi / 2, pi, 3 * pi / 2] if not half else [0, pi, 3 * pi / 2]
    if not half: petal_ring(g, (x, y, 6.70), .46, 16, .36, .10, math.radians(38), 'gold')
    prof = [(.45, 7.62), (.95, 7.72), (1.10, 7.92), (1.02, 8.08), (1.25, 8.14), (1.62, 8.30), (1.82, 8.52), (1.86, HB), (.3, HB)]
    for a in arms:                                 # кронштейны-капители с завитком
        d = np.array((cos(a), sin(a), 0)); s = np.array((-sin(a), cos(a), 0)) * .30 * k; V = []
        for sg in (-1, 1): V += [np.array((x, y, 0)) + d * q * k + s * sg + np.array((0, 0, z)) for q, z in prof]
        n = len(prof); F = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i + n, i + n + 1, i + 1, i) for i in range(n - 1)]; F = [f[::-1] for f in F]; add(g, V, F, ['stone', 'stone'] + ['gold' if i in (0, 5) else 'pale' for i in range(n - 1)], None, 40)
        c = np.array((x, y, 0)) + d * 1.42 * k; loft(g, [(8.32, .05, 0), (8.20, .13, 0), (8.05, .16, 0), (7.93, .10, 0), (7.86, .02, 0)], ['gold', 'red', 'gold', 'gold'], seg=8, c=(c[0], c[1], 0), ang=60)
BEAM = [(.42, HB), (.42, HB + .14), (.50, HB + .20), (.50, HB + .30), (.40, HB + .34), (.40, HB + .98), (.50, HB + 1.03), (.58, HB + 1.14), (.70, HB + 1.20), (.70, HB + 1.42)]
BM = ['stone', 'gold', 'red', 'stone', 's_frieze', 'gold', 'stone', 'gold', 's_petals']
def beam(p0, p1, sides=(1, 1), g='arch'):
    if sides[0]: ext(g, BEAM, (*p0, 0), (*p1, 0), BM)
    if sides[1]: ext(g, BEAM, (*p1, 0), (*p0, 0), BM)
    d = np.subtract(p1, p0); d = d / np.linalg.norm(d); n = np.array((d[1], -d[0])) * .42; a, b = np.array(p0), np.array(p1); quad(g, (*(a - n), HB), (*(b - n), HB), (*(b + n), HB), (*(a + n), HB), 'red')
CEIL = HB + 1.42
for x in (-P, P): pillar(x, S)
pillar(S, S)
beam((-S, S), (S, S)); beam((S, P), (P, S))          # квадрат колонн и диагональ восьмигранника
for x in (-P, P): beam((x, S), (x, WALL))
beam((S, S), (S, WALL)); beam((S, S), (WALL, S))
for x in (-S, -P, P, S): pillar(x, WALL - .12, True, 'wall', .86)
def torana(p0, p1, z0=6.25, top=HB - .04, n=72, foils=11, t=.17, g='arch'):
    """резная арка между колоннами: волна зубцов внизу, гребень-лотосы сверху, подвеска-бутон у каждого зубца"""
    a, b = np.array((*p0, 0.)), np.array((*p1, 0.)); L = np.linalg.norm(b - a); d = (b - a) / L; o = np.array((d[1], -d[0], 0)); r0 = .44 / L; f = np.linspace(0, 1, n + 1); q = 2 * f - 1
    arc_ = z0 + (top - .62 - z0) * np.cos(np.abs(q) ** 1.35 * pi / 2) ** .75; lo = arc_ + .17 * (np.abs(np.sin(foils * pi * f)) ** .7 - .5); hi = arc_ + .36 + .10 * np.abs(np.sin(foils * pi * f)); cr = hi + .20 + .10 * np.exp(-(q / .10) ** 2)
    X_ = a + d * (L * (r0 + (1 - 2 * r0) * f))[:, None]; S_ = np.concatenate([[0], np.cumsum(np.hypot(np.diff(X_ @ d), np.diff(arc_)))])
    Pt = lambda z, e: X_ + o * e + np.stack([0 * z, 0 * z, z], 1); rep = max(1, round(S_[-1] / .95))
    for e in (t, -t):
        for lo_, hi_, m, rp, e2 in ((lo, hi, 's_frieze', rep, e), (hi, cr, 's_petals', rep * 1.5, e * .55)):
            V = list(Pt(lo_, e2)) + list(Pt(hi_, e2)); U = [(x / S_[-1] * rp, v) for v in (0, 1) for x in S_]; F = [(i, i + 1, n + 2 + i, n + 1 + i) if e > 0 else (n + 1 + i, n + 2 + i, i + 1, i) for i in range(n)]; add(g, V, F, m, U, 40)
    for z, e0, e1, m in ((lo, t, -t, 's_petals'), (hi, t, t * .55, 'gold'), (hi, -t * .55, -t, 'gold'), (cr, t * .55, -t * .55, 'pale')): add(g, list(Pt(z, e0)) + list(Pt(z, e1)), [(i, n + 1 + i, n + 2 + i, i + 1) for i in range(n)], m, [(x, v) for v in (0, 1) for x in S_], 40)
    for k in range(foils - 1):                       # бутоны на остриях зубцов
        i = round((k + 1) / foils * n); c = X_[i]; loft(g, [(.02, .02, 0), (-.03, .07, 0), (-.10, .085, 0), (-.17, .05, 0), (-.23, .005, 0)], ['gold', 'pale', 'pale', 'gold'], seg=8, c=(c[0], c[1], lo[i] + .02), ang=60)
if M2: torana((-P, S), (P, S)); torana((P, S), (S, S), 6.45); torana((S, S), (S, P), 6.45); torana((P, S), (S, P))
log('колонны и балки')

# ---------- купол из уменьшающихся резных колец ----------
Q0, Q1 = pi / 4, 3 * pi / 4                       # четверть вокруг +Y
RINGS = 10; tt = np.linspace(0, math.radians(80), RINGS + 1); Rr = 11.75 * np.cos(tt); Zz = CEIL + .15 + 7.0 * np.sin(tt)
PAL = ['s_frieze', 'g_petals', 'b_medal', 's_frieze', 'g_frieze', 'g_petals', 'b_medal', 'g_frieze', 'r_medal', 'g_petals']
if M2: PAL = ['s_frieze', 's_petals', 's_medal', 's_frieze', 's_petals', 's_lattice', 's_medal2', 's_petals', 's_frieze', 'g_petals']
SOF = ['s_petals', 'r_medal', 's_petals', 'b_medal', 's_petals', 'r_medal', 's_petals', 'b_medal', 's_petals', 'g_petals']
loft('dome', [(CEIL, 13.2, 0), (CEIL, 11.75, 0), (CEIL + .15, 11.75, 0)], ['s_petals', 'gold'], a0=Q0, a1=Q1, seg=48, urep=12)
for i in range(RINGS):
    R0, R1, z0, z1 = Rr[i], Rr[i + 1], Zz[i], Zz[i + 1]; h, w = z1 - z0, R0 - R1; cusp = i in ((1, 4, 7) if not M2 else (1, 3, 5, 7)); n = [48, 32, 24, 32, 24, 24, 16, 16, 12, 12][i]
    rows = [(z0, R0, 0), (z0 + .74 * h, R0 - .10 * w, 0), (z0 + .74 * h, R0 - .30 * w, 0), (z0 + .84 * h, R0 - .36 * w, 0), (z0 + .84 * h, R0 - .46 * w, 0), (z0 + .95 * h, R0 - .50 * w, 0), (z1, R0 - .55 * w, 0), (z1 + .001, R1, 0)]
    def rad(k, a, t, n=n, cusp=cusp, w=w): return a + (.20 * w * (abs(sin(n * t / 2)) ** .6 - 1) if cusp and 1 < k < 6 else 0)
    o = loft('dome', rows, [PAL[i], 'red', 'gold', 'red' if i % 2 else 'blue', 'gold', 'red', SOF[i] if not M2 else ('s_petals' if i % 2 == 0 else 'r_medal')], a0=Q0, a1=Q1, seg=96 if cusp else 48, urep=1, rad=rad)
    uv = o.data.uv_layers['detail'].data; vs = o.data.vertices; rep = max(1, round(R0 * pi / 2 / max(h * .74, .5) / (2 if 'petals' in PAL[i] else 1)))
    for f in o.data.polygons:
        zs = [vs[v].co.z for v in f.vertices]
        rs = [math.hypot(vs[v].co.x, vs[v].co.y) for v in f.vertices]; flat = max(rs) - min(rs) > .05 and max(zs) - min(zs) < .02
        for li, vi in zip(f.loop_indices, f.vertices): uv[li].uv = (uv[li].uv[0] * (max(1, round(R0 * pi / 2 / max(.45 * w, .4) / (4 if 'petals' in SOF[i] else 1))) if flat else rep), (max(rs) - math.hypot(vs[vi].co.x, vs[vi].co.y)) / (max(rs) - min(rs)) if flat else (vs[vi].co.z - min(zs)) / max(max(zs) - min(zs), 1e-4))
    if i in (0, 2, 3, 5, 8): petal_ring('dome', (0, 0, z0 + .80 * h), R0 - .34 * w, {0: 80, 2: 64, 3: 64, 5: 48, 8: 24}[i], .30 * h + .22, 2.9 * R0 / {0: 80, 2: 64, 3: 64, 5: 48, 8: 24}[i], math.radians(-70), 'gold' if i in (2, 5) else 'pale', Q0, Q1, bulge=-1)
Rt, Zt = Rr[-1], Zz[-1]                             # центральный подвесной лотос
loft('dome', [(Zt, Rt, 0), (Zt + .1, 1.2, 0), (Zt - .05, .95, 0), (Zt - .35, .80, 0), (Zt - .5, 1.05, 0), (Zt - .65, .95, 0), (Zt - 1.0, .55, 0), (Zt - 1.2, .62, 0), (Zt - 1.5, .40, 0), (Zt - 1.8, .20, 0), (Zt - 2.1, .05, 0), (Zt - 2.2, .001, 0)], ['b_medal', 'gold', 'red', 'gold', 'red', 'gold', 'stone', 'gold', 'red', 'gold', 'gold'], a0=Q0, a1=Q1, seg=16, urep=1, ang=50)
for r, z, n, l, a in ((.95, -.45, 16, .75, -20), (.70, -.85, 12, .62, -40), (.45, -1.35, 8, .5, -58)): petal_ring('dome', (0, 0, Zt + z), r, n, l, 2.6 * r / n * 1.25, math.radians(a), 'pale' if n == 12 else 'gold', Q0, Q1)
for k in range(4):                                  # подвески по кругу
    t = Q0 + (k + .5) * pi / 8; r = Rr[3] - .1; loft('dome', [(Zz[3] + .1, .10, 0), (Zz[3] - .25, .16, 0), (Zz[3] - .32, .30, 0), (Zz[3] - .6, .26, 0), (Zz[3] - .95, .08, 0), (Zz[3] - 1.05, .01, 0)], ['stone', 'gold', 'red', 'gold', 'gold'], seg=12, c=(r * cos(t), r * sin(t), 0), ang=60)
# потолок галереи: кессоны
for x0, x1, y0, y1 in [(-P, 0, S, 15), (0, P, S, 15), (-P, 0, 15, 18), (0, P, 15, 18)] + [(a, b, c, d) for a, b in ((P, 8.5), (8.5, S), (-8.5, -P), (-S, -8.5)) for c, d in ((S, 15), (15, 18))] + [(S, 15, S, 15), (15, 18, S, 15), (S, 15, 15, 18), (15, 18, 15, 18)]:
    quad('dome', (x0, y0, CEIL - .02), (x0, y1, CEIL - .02), (x1, y1, CEIL - .02), (x1, y0, CEIL - .02), 'b_medal' if (round(x0) + round(y0)) % 2 else 'r_medal')
add('dome', [(P, S, CEIL - .01), (S, S, CEIL - .01), (S, P, CEIL - .01)], [(0, 1, 2)], 'b_medal', [(0, 0), (2, 0), (2, 2)])
log('купол')

# ---------- стена с порталом, окнами-джали и нишами ----------
g = 'wall'
def arch(w, zs, h, n=48, foils=9):                   # многолопастная стрельчатая арка
    out = []
    for i in range(n + 1):
        f = pi * i / n; k = 1 + .085 * (abs(sin(foils * f / 2)) - .5); tip = .16 * math.exp(-((f - pi / 2) / .16) ** 2); out.append((-w * cos(f) * k, zs + h * sin(f) * k + tip * h))
    return [(-w, 0)] + out + [(w, 0)]
def strip(A_, B_, y, m, uvu=1.0, z0=0):              # лицевая полоса между двумя контурами
    V = [(p[0], y, p[1] + z0) for p in A_] + [(p[0], y, p[1] + z0) for p in B_]; n = len(A_); L = np.cumsum([0] + [math.dist(A_[i], A_[i + 1]) for i in range(n - 1)]); U = [(l / uvu, 0) for l in L] + [(l / uvu, 1) for l in L]
    return add(g, V, [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)][::1], m, U)
def corners(O, x0, x1, z0, z1, y, m):                # углы прямоугольника, которые срезает лучевая полоса
    n = len(O); on = lambda p: (abs(p[0] - x0) < 1e-4, abs(p[0] - x1) < 1e-4, abs(p[1] - z0) < 1e-4, abs(p[1] - z1) < 1e-4)
    for i in range(n):
        a, b = O[i], O[(i + 1) % n]; A1, B1 = on(a), on(b)
        for sx, X0 in ((0, x0), (1, x1)):
            for sz, Z0 in ((2, z0), (3, z1)):
                if ((A1[sx] and B1[sz]) or (A1[sz] and B1[sx])) and min(math.dist(a, (X0, Z0)), math.dist(b, (X0, Z0))) > 1e-3: add(g, [(a[0], y, a[1]), (b[0], y, b[1]), (X0, y, Z0)], [(0, 1, 2)], m)
def reveal(A_, y0, y1, m, z0=0):
    n = len(A_); return add(g, [(p[0], y0, p[1] + z0) for p in A_] + [(p[0], y1, p[1] + z0) for p in A_], [(i, n + i, n + i + 1, i + 1) for i in range(n - 1)], m, [(i * .3, 0) for i in range(n)] + [(i * .3, 1) for i in range(n)], 30)
def shift(A_, dx): return [(p[0] + dx, p[1]) for p in A_]
W = [(3.45, 4.3, 2.75), (3.05, 4.2, 2.45), (2.70, 4.1, 2.18), (2.35, 4.0, 1.90)]; cur = [arch(*w) for w in W]
box_top = 7.75
def rect_of(A_, w, top):                             # точки прямоугольника напротив точек арки
    o = []
    for x, z in A_:
        if z <= 1e-6: o.append((math.copysign(w, x), 0)); continue
        cz = 3.6; dx, dz = x, z - cz; k = min(w / abs(dx) if abs(dx) > 1e-6 else 1e9, ((top - cz) / dz) if dz > 1e-6 else (cz / -dz if dz < -1e-6 else 1e9)); o.append((dx * k, cz + dz * k))
    return o
o_ = strip(cur[0], rect_of(cur[0], 4.35, box_top), 17.45, 's_lattice', 1.5)
if M2: ul = o_.data.uv_layers['detail'].data; [setattr(ul[li], 'uv', (o_.data.vertices[vi].co.x / 1.45 + .5, o_.data.vertices[vi].co.z / 1.45)) for f in o_.data.polygons for li, vi in zip(f.loop_indices, f.vertices)]
corners(rect_of(cur[0], 4.35, box_top), -4.35, 4.35, 0, box_top, 17.45, 'stone')
for i in range(3): reveal(cur[i], 17.45 + .3 * i, 17.75 + .3 * i, ['red', 'stone', 'red'][i]); strip(cur[i + 1], cur[i], 17.75 + .3 * i, ['g_petals', 's_petals', 'gold'][i], 1.6)
reveal(cur[3], 18.35, 19.0, 'stone')
for sx in (-1, 1): quad(g, (sx * 4.35, 17.45, 0), (sx * 4.35, 18, 0), (sx * 4.35, 18, box_top), (sx * 4.35, 17.45, box_top), 'stone') if sx > 0 else quad(g, (-4.35, 18, 0), (-4.35, 17.45, 0), (-4.35, 17.45, box_top), (-4.35, 18, box_top), 'stone')
ext(g, [(0, 0), (.22, .06), (.22, .16), (.42, .30), (.55, .42), (.50, .52), (0, .60)], (-4.45, 17.45, box_top), (4.45, 17.45, box_top), ['gold', 'red', 'stone', 'stone', 'gold', 'stone'], ends=True)
for i in range(4): loft(g, [(0, .5 - .08 * i, 0), (.18, .5 - .08 * i, 0), (.2, .4 - .08 * i, 0)], 'gold' if i % 2 else 'stone', seg=16, c=(0, 17.3, box_top + .55 + i * .1))
# святилище: золотой медальон «Ом» и светильники
YB = 23.0; WX = 3.6; HZ = 7.6
quad(g, (-WX, YB, 0), (WX, YB, 0), (WX, YB, HZ), (-WX, YB, HZ), 's_lattice', ((0, 0), (2, 0), (2, 2), (0, 2)))
quad(g, (-WX, 19, 0), (-WX, YB, 0), (-WX, YB, HZ), (-WX, 19, HZ), 's_lattice'); quad(g, (WX, YB, 0), (WX, 19, 0), (WX, 19, HZ), (WX, YB, HZ), 's_lattice'); quad(g, (-WX, 19, HZ), (-WX, YB, HZ), (WX, YB, HZ), (WX, 19, HZ), 'red')
strip(cur[3], rect_of(cur[3], WX, HZ), 19.0, 'stone')
quad(g, (-WX, 17.47, .36), (WX, 17.47, .36), (WX, YB, .36), (-WX, YB, .36), 'floor2')
for i in range(3): yy = 16.35 + .36 * i; quad(g, (-3.9, yy, .12 * i), (3.9, yy, .12 * i), (3.9, yy, .12 * (i + 1)), (-3.9, yy, .12 * (i + 1)), 'pale'); quad(g, (-3.9, yy, .12 * (i + 1)), (3.9, yy, .12 * (i + 1)), (3.9, yy + .4, .12 * (i + 1)), (-3.9, yy + .4, .12 * (i + 1)), 'floor2'); [quad(g, *(((sx * 3.9, yy, .12 * i), (sx * 3.9, 17.45, .12 * i), (sx * 3.9, 17.45, .12 * (i + 1)), (sx * 3.9, yy, .12 * (i + 1)))[::sx]), 'pale') for sx in (-1, 1)]
OZ = 4.0
def disc(R0, R1, y0, y1, m, seg=48, ur=12):          # кольцо на задней стене
    V = [(r * cos(2 * pi * j / seg), y, OZ + r * sin(2 * pi * j / seg)) for r, y in ((R0, y0), (R1, y1)) for j in range(seg + 1)]; W_ = seg + 1; add(g, V, [(j, j + 1, W_ + j + 1, W_ + j)[::-1] for j in range(seg)], m, [(ur * j / seg, v) for v in (0, 1) for j in range(seg + 1)], 60)
disc(.001, 1.45, 22.80, 22.80, 'red' if not M2 else 'blue'); disc(1.45, 1.55, 22.80, 22.62, 'gold'); disc(1.55, 1.70, 22.62, 22.62, 'gold'); disc(1.70, 2.35, 22.62, 22.85, 'g_petals', ur=4); disc(2.35, 2.50, 22.85, 22.99, 'red')
def om_sign():
    t = bpy.data.curves.new('om', 'FONT'); t.body = '\u0950'; t.font = bpy.data.fonts.load('C:/Windows/Fonts/' + next(f for f in ('Nirmala.ttc', 'Nirmala.ttf', 'mangal.ttf') if os.path.exists('C:/Windows/Fonts/' + f)))
    t.extrude = .05; t.bevel_depth = .025; t.bevel_resolution = 1; t.resolution_u = 6; t.size = 1; o = bpy.data.objects.new('om', t); SC.collection.objects.link(o); bpy.context.view_layer.update(); me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o)
    v = np.empty(len(me.vertices) * 3, 'f4'); me.vertices.foreach_get('co', v); v = v.reshape(-1, 3); lo, hi = v.min(0), v.max(0); log('знак Ом', (hi - lo).round(2), 'точек', len(v)); k = 2.05 / (hi - lo)[:2].max(); c = (lo + hi) / 2
    add(g, [((p[0] - c[0]) * k, 22.68 - (p[2] - c[2]) * k, OZ + (p[1] - c[1]) * k) for p in v], [tuple(f.vertices) for f in me.polygons], 'gold', None, 50)
om_sign()
# простенки
BASE = [(1.0, 0), (1.0, .32), (.80, .36), (.62, .62), (.74, .70), (.74, .84), (.52, .92), (.40, 1.18), (.48, 1.24), (.48, 1.36), (.18, 1.42), (0, 1.42)]; BMt = ['stone', 'gold', 's_petals', 'stone', 'red', 'stone', 's_petals', 'gold', 'stone', 'stone', 'stone']
CORN = [(q[0] - .10, q[1]) for q in BEAM]; CORN = [(0, HB - .25), (.3, HB)] + CORN
for x0, x1 in ((-WALL, -4.35), (4.35, WALL)):
    ext(g, BASE, (x0, WALL, 0), (x1, WALL, 0), BMt); ext(g, CORN, (x0, WALL, 0), (x1, WALL, 0), ['stone', 'gold'] + BM)
ext(g, CORN, (-4.4, WALL, 0), (4.4, WALL, 0), ['stone', 'gold'] + BM)
quad(g, (-4.4, WALL, box_top), (4.4, WALL, box_top), (4.4, WALL, HB), (-4.4, WALL, HB), 'stone')
def bay(xc, x0, x1, window):
    ca = arch(1.62, 5.15, 1.55, 40, 7); ca = [(x, max(z, 2.35)) for x, z in ca]; out = [(math.copysign(max(abs(q[0]), 0), q[0]) if False else q[0], q[1]) for q in ca]; fr = [(x * 1.17, 2.35 + (z - 2.35) * 1.07 if z > 2.36 else 2.2) for x, z in ca]
    hw = (x1 - x0) / 2; cx = (x0 + x1) / 2 - xc
    def rc(p):
        x, z = p; dz, dx = z - 4.2, x; k = min(((hw + (cx if dx > 0 else -cx)) / abs(dx)) if abs(dx) > 1e-6 else 1e9, ((HB - 4.2) / dz) if dz > 1e-6 else ((4.2 - 1.42) / -dz if dz < -1e-6 else 1e9)); return (dx * k, 4.2 + dz * k)
    fw = list(fr)
    for X0, Z0 in ((x0 - xc, HB), (x1 - xc, HB), (x0 - xc, 1.42), (x1 - xc, 1.42)):
        for i in range(len(fw)):
            a, b = fw[i], fw[(i + 1) % len(fw)]; ex, ez = b[0] - a[0], b[1] - a[1]; D = X0 * -ez + (Z0 - 4.2) * ex
            if abs(D) < 1e-9: continue
            s_ = (a[0] * -ez + (a[1] - 4.2) * ex) / D; q = (X0 * s_, 4.2 + (Z0 - 4.2) * s_); f_ = ((q[0] - a[0]) * ex + (q[1] - a[1]) * ez) / (ex * ex + ez * ez)
            if s_ > 0 and -1e-6 <= f_ <= 1 + 1e-6:
                if 1e-4 < f_ < 1 - 1e-4:
                    if i + 1 < len(fw): fw.insert(i + 1, q)
                    elif X0 * fr[0][0] > 0: fw.insert(0, q)
                    else: fw.append(q)
                break
    rw = [rc(p) for p in fw]; assert all(min(math.dist(p, (X0, Z0)) for p in rw) < 1e-3 for X0 in (x0 - xc, x1 - xc) for Z0 in (1.42, HB)), 'угол стены не закрыт'
    strip(shift(fw, xc), shift(rw, xc), WALL, 's_block'); add(g, [(xc + p[0], WALL, p[1]) for p in (fw[0], fw[-1], rw[-1], rw[0])], [(3, 2, 1, 0)], 's_block')
    for a, b in ((x0, xc - 1.8), (xc + 1.8, x1)): quad(g, (a, WALL + .015, 1.4), (b, WALL + .015, 1.4), (b, WALL + .015, HB), (a, WALL + .015, HB), 's_block')   # подложка под стыками
    strip(shift(ca, xc), shift(fr, xc), 17.82, 'g_petals', 1.4); reveal(shift(fr, xc)[::-1], 17.82, 18.0, 'stone'); reveal(shift(ca, xc), 17.82, 18.45, 'red'); quad(g, (xc - 1.95, 17.6, 2.35), (xc + 1.95, 17.6, 2.35), (xc + 1.95, 18.45, 2.35), (xc - 1.95, 18.45, 2.35), 'pale'); ext(g, [(-.11, 0), (0, 0), (.2, .08), (.3, .2), (.3, .32), (.28, .33), (-.11, .33)], (xc - 1.95, 17.9, 2.03), (xc + 1.95, 17.9, 2.03), ['stone', 'stone', 'gold', 's_petals', 'stone', 'stone'], ends=True)
    V = [(xc + x, 18.44, z) for x, z in ca]; add(g, V, [tuple(range(len(V)))], 'jali' if window else 's_medal2', [((x + 1.8) / 3.6 * (1.0 if window else 1), (z - 2.35) / (3.6 if window else 4.6)) for x, z in ca])
    quad(g, (xc - 1.9, WALL - .02, 7.15), (xc + 1.9, WALL - .02, 7.15), (xc + 1.9, WALL - .02, 8.05), (xc - 1.9, WALL - .02, 8.05), 's_frieze', ((0, 0), (3, 0), (3, 1), (0, 1)))
    if not window: brass_lamp(xc, 17.95, 2.35, .55)
def smooth(rows, n=4):                               # плавный профиль через заданные точки (Катмулл — Ром)
    P_ = [np.array(q[:2], float) for q in rows]; out = []
    for i in range(len(P_) - 1):
        a, b, c, d = P_[max(i - 1, 0)], P_[i], P_[i + 1], P_[min(i + 2, len(P_) - 1)]
        for k in range(n): t = k / n; q = .5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3); q = b * .35 * (1 - t) + c * .35 * t + q * .65; out.append((q[0], max(q[1], .002), 0))
    return out + [(P_[-1][0], P_[-1][1], 0)]
def vilakku(x, y, z, k, g='wall', fine=2, seg=40):    # двухъярусный храмовый светильник: точёная ножка с дольками, чаши с носиками под фитили, бутон
    P_ = [(0, .44), (.05, .455), (.09, .44), (.11, .38), (.17, .35), (.22, .24), (.27, .15), (.31, .10), (.34, .10), (.38, .15), (.46, .185), (.54, .15), (.58, .09), (.62, .075), (.66, .105), (.69, .105), (.73, .07), (1.0, .060), (1.04, .095), (1.08, .095), (1.12, .065), (1.22, .13), (1.32, .15), (1.40, .11), (1.46, .07), (1.52, .06), (1.58, .10), (1.64, .22), (1.72, .40), (1.77, .50), (1.80, .51), (1.805, .48), (1.765, .36), (1.75, .10), (1.80, .075), (1.90, .06), (1.96, .10), (2.0, .10), (2.05, .06), (2.14, .09), (2.20, .24), (2.25, .31), (2.275, .315), (2.277, .29), (2.245, .20), (2.24, .06), (2.32, .05), (2.38, .09), (2.46, .115), (2.54, .09), (2.62, .04), (2.72, .012), (2.77, .002)]
    rows = smooth(P_, fine); R0 = [q[1] for q in rows]; Z0 = [q[0] for q in rows]
    def rad(i, a, t):
        h = Z0[i]; lobe = next((n for lo, hi, n in ((.35, .57, 12), (1.13, 1.45, 10), (1.60, 1.70, 16), (2.12, 2.19, 12), (2.35, 2.60, 8)) if lo < h < hi), 0); q = 1 + (.17 * (abs(sin(lobe * t / 2)) ** .6 - .7) if lobe else 0)
        for lo, hi, n, rm in ((1.70, 1.81, 8, .33), (2.19, 2.28, 6, .20)):
            if lo < h < hi and R0[i] > rm: q += .17 * max(0, cos(n * (t - pi / 2) / 2)) * 0 + .17 * abs(cos(n * (t - pi / 2) / 2)) ** 14
        return a * q
    loft(g, [(a * k, b * k, 0) for a, b, _ in rows], 'gold', seg=seg, c=(x, y, z), ang=75, rad=rad)
    petal_ring(g, (x, y, z + .305 * k), .125 * k, 12, .27 * k, .085 * k, math.radians(-26), 'gold'); petal_ring(g, (x, y, z + 1.535 * k), .065 * k, 10, .23 * k, .07 * k, math.radians(14), 'gold', curl=.2); petal_ring(g, (x, y, z + 2.31 * k), .05 * k, 8, .15 * k, .045 * k, math.radians(52), 'gold')
    for n, R, h, f in ((8, .565, 1.805, .30), (6, .345, 2.28, .25)):
        for j in range(n): t = 2 * pi * j / n + pi / 2; FLAMES.append((x + R * k * cos(t), y + R * k * sin(t), z + h * k, f * max(k, .8)))
def brass_lamp(x, y, z, k, g='wall'):                # напольный светильник-виллаку с пятью огнями
    loft(g, smooth([(a * k, b * k, n) for a, b, n in [(0, .42, 0), (.10, .42, 0), (.18, .20, 0), (.30, .09, 0), (.55, .14, 0), (.62, .07, 0), (1.25, .07, 0), (1.32, .15, 0), (1.42, .15, 0), (1.48, .07, 0), (1.80, .06, 0), (1.86, .20, 0), (1.98, .46, 0), (2.06, .48, 0), (2.02, .40, 0), (2.02, .06, 0), (2.14, .045, 0), (2.22, .06, 0), (2.29, .095, 0), (2.36, .10, 0), (2.44, .065, 0), (2.53, .022, 0), (2.60, .003, 0)]]), 'gold', seg=40, c=(x, y, z), ang=70)
    for j in range(5): t = 2 * pi * j / 5 - pi / 2; FLAMES.append((x + .42 * k * cos(t), y + .42 * k * sin(t), z + 2.06 * k, .30 * max(k, .75)))
for sx in (-1, 1): bay(sx * 8.5, *sorted((sx * 4.35, sx * 12)), True); bay(sx * 15, *sorted((sx * 12, sx * 18)), M2); (vilakku(sx * 3.35, 15.7, 0, 1.15), vilakku(sx * 2.2, 21.6, .36, .95, fine=1, seg=32)) if M2 else (brass_lamp(sx * 3.35, 15.7, 0, 1.15), brass_lamp(sx * 2.2, 21.6, .36, .95))
g = 'floor'
# пол: тёмный полированный камень, светлые дорожки и круг
def fl(pts, m, z=0): add(g, [(x, y, z) for x, y in pts], [tuple(range(len(pts)))], m)
arc = lambda R, n=24: [(R * cos(t), R * sin(t)) for t in np.linspace(Q0, Q1, n + 1)]
def ringf(R0, R1, m, z=0.0): a, b = arc(R0), arc(R1); add(g, [(x, y, z) for x, y in a + b], [(i + 25, i + 26, i + 1, i)[::-1] if False else (i, 25 + i, 26 + i, i + 1) for i in range(24)], m, [(i, v) for v in (0, 1) for i in range(25)])
def flat_sq(R0, m): a = arc(R0); b = [(x / y * WALL, WALL) for x, y in a]; add(g, [(x, y, 0) for x, y in a + b], [(i, 25 + i, 26 + i, i + 1) for i in range(24)], m)
add(g, [(0, 0, 0)] + [(x, y, 0) for x, y in arc(10.4)], [(0, i + 1, i + 2) for i in range(24)], 'floor'); ringf(10.4, 10.55, 'gold'); ringf(10.55, 11.3, 'f_lotus'); ringf(11.3, 11.45, 'gold'); flat_sq(11.45, 'floor')
if M2:                                               # мозаика в середине: большой лотос и полосы чёрного мрамора
    s_ = 'floor'; q_ = arc(5.0); add(g, [(0, 0, .004)] + [(x, y, .004) for x, y in q_], [(0, i + 1, i + 2) for i in range(24)], 'f_medal', [(.5, .5)] + [(.5 + x * .086, .5 + y * .086) for x, y in q_]); ringf(5.0, 5.35, 'inlay', .004); ringf(5.35, 5.45, 'gold', .004); ringf(9.7, 10.0, 'inlay', .004)
log('стены')

# ---------- гирлянды, колокола, лампады ----------
def swag(p0, p1, sag, r=.105, m='marigold'):
    n = max(8, int(math.dist(p0, p1) / .16)); blooms([(p0[0] + (p1[0] - p0[0]) * t, p0[1] + (p1[1] - p0[1]) * t, p0[2] + (p1[2] - p0[2]) * t - sag * 4 * t * (1 - t)) for t in np.linspace(0, 1, n)], r, m, .15)
def strand(x, y, z, L, m, r=.09): n = int(L / .15); blooms([(x, y, z - L * t) for t in np.linspace(0, 1, n)], r, m, .14); loft('arch', smooth([(0, .03, 0), (-.08, .14, 0), (-.20, .12, 0), (-.30, .02, 0)], 3), 'marigold2' if m == 'marigold' else 'marigold', seg=16, c=(x, y, z - L), ang=70)
def bell(x, y, z, k=1.0): tube('arch', [(x, y, HB), (x, y, z + .5 * k)], .025, 'gold', 5); loft('arch', smooth([(.52 * k, .02, 0), (.50 * k, .09 * k, 0), (.42 * k, .17 * k, 0), (.20 * k, .23 * k, 0), (.04 * k, .33 * k, 0), (0, .34 * k, 0), (.03 * k, .27 * k, 0), (.3 * k, .15 * k, 0)]), 'gold', seg=40, c=(x, y, z), ang=75); loft('arch', [(.2 * k, .02, 0), (-.02, .02, 0), (-.06 * k, .07 * k, 0), (-.12 * k, .02, 0)], 'gold', seg=6, c=(x, y, z), ang=80)
def side(a, b, n=3):
    a, b = np.array(a, float), np.array(b, float); d = (b - a) / np.linalg.norm(b - a); o = np.array((d[1], -d[0])) * .50; o = o if np.dot(o, a) < 0 else -o; a, b = a + d * 1.95 + o, b - d * 1.95 + o; z = HB + .12
    for i in range(n): p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n; swag((*p, z), (*q, z), .62, m='marigold' if i % 2 == 0 else 'marigold2')
    for i in range(n + 1): p = a + (b - a) * i / n; strand(*p, z, 1.05, 'marigold2' if i % 2 else 'marigold')
side((-P, S), (P, S)); side((P, S), (S, P)); bell(0, S, 7.0, 1.25); bell(8.485, 8.485, 7.0, 1.25)
for sx in (-1, 1): strand(sx * 3.95, 17.25, 7.6, 3.4, 'marigold', .10); strand(sx * 3.70, 17.25, 7.6, 2.5, 'marigold2', .09)
def hang1(x, y, z):                                  # подвесная лампада-лотос
    tube('arch', [(x, y, CEIL), (x, y, z + .55)], .02, 'gold', 5); [tube('arch', [(x, y, z + .55), (x + .38 * cos(t), y + .38 * sin(t), z + .05)], .014, 'gold', 4) for t in (0, 2.094, 4.189)]
    loft('arch', [(-.30, .02, 0), (-.24, .10, 0), (-.18, .10, 0), (-.12, .28, 0), (.03, .42, 0), (.06, .42, 0), (.0, .34, 0), (-.02, .02, 0)], 'gold', seg=28, c=(x, y, z), ang=50); petal_ring('arch', (x, y, z - .16), .26, 12, .34, .10, math.radians(48), 'gold')
    for j in range(6): t = 2 * pi * j / 6; FLAMES.append((x + .33 * cos(t), y + .33 * sin(t), z + .05, .26))
def hang2(x, y, z):                                 # подвесная лампада: цепь из звеньев, купол-зонтик, чаша с восемью носиками и бутоном снизу
    n = max(2, int((CEIL - z - 1.10) / .13)); rows = []
    for i in range(n): h = CEIL - (i + 1) * (CEIL - z - 1.10) / n; d = (CEIL - z - 1.10) / n; rows = [(h, .010, 0), (h + d * .25, .034, 0), (h + d * .75, .034, 0)] + rows if False else [(h + d * f, r_, 0) for f, r_ in ((.0, .010), (.22, .034), (.78, .034))] + rows
    loft('arch', rows + [(CEIL, .010, 0)], 'gold', seg=6, c=(x, y, 0), ang=50)
    loft('arch', smooth([(.86, .20, 0), (.88, .21, 0), (.95, .13, 0), (1.0, .055, 0), (1.05, .075, 0), (1.10, .02, 0)], 3), 'gold', seg=24, c=(x, y, z), ang=70)
    for t in (0, 2.094, 4.189):
        a, b = np.array((x + .17 * cos(t), y + .17 * sin(t), z + .88)), np.array((x + .37 * cos(t), y + .37 * sin(t), z + .05)); L = [a + (b - a) * f for f in np.linspace(0, 1, 13)]; tube('arch', L, .014, 'gold', 5, 0); [loft('arch', [(-.028, .004, 0), (0, .026, 0), (.028, .004, 0)], 'gold', seg=6, c=tuple(q), ang=80) for q in L[1:-1:2]]
    P_ = [(-.46, .002), (-.42, .035), (-.36, .055), (-.31, .03), (-.28, .05), (-.24, .13), (-.18, .13), (-.14, .25), (-.06, .37), (.01, .43), (.045, .44), (.05, .41), (.0, .30), (-.02, .06), (.03, .05), (.09, .08), (.16, .065), (.24, .01)]; R_ = smooth(P_, 2)
    loft('arch', R_, 'gold', seg=40, c=(x, y, z), ang=75, rad=lambda i, a, t: a * (1 + (.15 * abs(cos(4 * t)) ** 14 if R_[i][0] > -.08 and a > .27 else .06 * (abs(cos(8 * t)) - .6) if -.17 < R_[i][0] < -.05 else 0)))
    petal_ring('arch', (x, y, z - .235), .13, 12, .25, .075, math.radians(18), 'gold', curl=.25)
    for j in range(8): t = 2 * pi * j / 8; FLAMES.append((x + .485 * cos(t), y + .485 * sin(t), z + .05, .26))
hang = hang2 if M2 else hang1
for x in (-8.5, 8.5): hang(x, 14.6, 5.2)
hang(14.9, 14.9, 5.2); hang(0, 14.6, 6.2)
def diya(x, y, z):
    if M2: Q = smooth([(0, .10, 0), (.02, .115, 0), (.04, .09, 0), (.10, .165, 0), (.135, .185, 0), (.14, .165, 0), (.10, .12, 0), (.09, .01, 0)], 2); loft('arch', Q, 'gold', seg=28, c=(x, y, z), ang=70, rad=lambda i, a, t: a * (1 + (.35 * max(0, cos(t + pi / 2)) ** 10 if a > .12 and Q[i][0] > .06 else 0))); FLAMES.append((x, y - .215, z + .13, .26)); return
    loft('arch', [(0, .07, 0), (.03, .09, 0), (.10, .16, 0), (.12, .16, 0), (.09, .13, 0), (.08, .01, 0)], 'gold', seg=16, c=(x, y, z), ang=60); FLAMES.append((x, y, z + .10, .24))
for x, y in ((-P, S), (P, S), (S, S)):
    for dx, dy in ((-.55, -1.25), (0, -1.35), (.55, -1.25)): diya(x + dx, y + dy, 0)
log('украшения; огней в четверти', len(FLAMES))

# ---------- объединение и повороты ----------
JO = {}
for k, os_ in PARTS.items():
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in os_]; bpy.context.view_layer.objects.active = os_[0]; bpy.ops.object.join(); o = bpy.context.object; o.name = k; JO[k] = o; o.data.calc_loop_triangles(); log(k, 'треугольников', len(o.data.loop_triangles), 'материалов', len(o.data.materials))
    for q in (1, 2, 3): c = bpy.data.objects.new(f'{k}_{q}', o.data); c.rotation_euler[2] = q * pi / 2; SC.collection.objects.link(c)
json.dump([[round(v, 3) for v in f] for f in FLAMES], open(os.path.join(OUT, 'flames.json'), 'w'))

# ---------- свет ----------
KEY = .30 if not M2 else .105
def light(kind, loc, e, col, size=.3, rot=None, sy=None, spread=None):
    for q in range(4):
        L = bpy.data.lights.new('L', kind); L.energy = e * KEY; L.color = col; c, s = cos(q * pi / 2), sin(q * pi / 2); o = bpy.data.objects.new('L', L); o.location = (loc[0] * c - loc[1] * s, loc[0] * s + loc[1] * c, loc[2])
        if kind == 'AREA':
            L.size = size
            if sy: L.shape = 'RECTANGLE'; L.size_y = sy
            if spread: L.spread = spread
            r = list(rot or (0, 0, 0)); o.rotation_euler = (r[0], r[1], r[2] + q * pi / 2)
        else: L.shadow_soft_size = size
        SC.collection.objects.link(o)
if not M2:
    WARM, DAY = (1, .58, .26), (1, .93, .82)
    for x in (-8.5, 8.5): light('AREA', (x, 18.3, 4.9), 3400, DAY, 2.6, (-pi / 2 + .62, 0, 0), 3.4, .9); light('AREA', (x, 18.3, 4.5), 420, DAY, 2.6, (-pi / 2, 0, 0), 3.4); light('POINT', (x, 14.6, 5.9), 210, WARM, .35)
    light('POINT', (14.9, 14.9, 5.9), 260, WARM, .35); light('POINT', (0, 14.6, 6.9), 190, WARM, .35)
    for sx in (-1, 1): light('POINT', (sx * 3.35, 15.5, 2.9), 120, WARM, .25); light('POINT', (sx * 2.1, 21.4, 2.9), 420, (1, .66, .30), .3); light('POINT', (sx * 15, 17.4, 3.9), 40, WARM, .2)
    light('POINT', (0, 20.2, 6.6), 380, (1, .70, .36), .4)
    for x, y in ((-P, S), (P, S), (S, S)): light('POINT', (x, y - 1.35, .45), 26, WARM, .15)
    for k in range(2): t = pi / 2 + (k - .5) * pi / 4; light('AREA', (11.3 * cos(t), 11.3 * sin(t), CEIL + .3), 230, (1, .72, .42), 6.5, (pi + .5, 0, t - pi / 2), .4)
    light('POINT', (0, 4.5, 11.5), 200, (1, .74, .46), 1.2)
    light('POINT', (0, 4.0, 5.5), 130, (1, .86, .70), 1.5)
    #; SC.world = wd; wd.use_nodes = True; wd.node_tree.nodes['Background'].inputs[0].default_value = (.9, .6, .4, 1); wd.node_tree.nodes['Background'].inputs[1].default_value = .02
else:                                                # белый мрамор: много дневного света из окон и из-под купола, лампы — только тёплые пятна
    WARM, DAY = (1, .66, .36), (.90, .95, 1)
    for x in (-15, -8.5, 8.5, 15): light('AREA', (x, 18.3, 4.9), 1700, (1, .95, .86), 2.6, (-pi / 2 + .62, 0, 0), 3.4, .9); light('AREA', (x, 18.3, 4.5), 520, DAY, 2.6, (-pi / 2, 0, 0), 3.4)
    for x in (-8.5, 8.5): light('POINT', (x, 14.6, 5.62), 300, WARM, .45)
    light('POINT', (14.9, 14.9, 5.62), 340, WARM, .45); light('POINT', (0, 14.6, 6.62), 300, WARM, .45)
    for sx in (-1, 1): light('POINT', (sx * 3.35, 14.9, 3.3), 260, WARM, .4); light('POINT', (sx * 2.0, 20.7, 3.3), 560, (1, .72, .40), .3)
    light('POINT', (0, 20.2, 6.6), 560, (1, .76, .46), .4)
    for x, y in ((-P, S), (P, S), (S, S)): light('POINT', (x, y - 1.35, .45), 60, WARM, .15)
    for k in range(2): t = pi / 2 + (k - .5) * pi / 4; light('AREA', (11.3 * cos(t), 11.3 * sin(t), CEIL + .3), 520, (1, .80, .54), 6.5, (pi + .5, 0, t - pi / 2), .4)
    light('AREA', (0, 0, 14.5), 420, (.92, .96, 1), 5.0, (0, 0, 0)); light('POINT', (0, 4.0, 6.5), 90, (1, .93, .84), 1.5)
wd = bpy.data.worlds.new('w'); SC.world = wd; wd.use_nodes = True; wd.node_tree.nodes['Background'].inputs[0].default_value = (.9, .6, .4, 1) if not M2 else (.8, .88, 1, 1); wd.node_tree.nodes['Background'].inputs[1].default_value = .02
SC.render.engine = 'CYCLES'; SC.cycles.device = 'CPU'; SC.cycles.max_bounces = 6; SC.cycles.diffuse_bounces = 5; SC.cycles.sample_clamp_indirect = 4; SC.view_settings.view_transform = 'Standard'
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'temple_out.py'), encoding='utf-8').read())
